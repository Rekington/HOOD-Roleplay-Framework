extends Node
## Tester checks for the KASTEL Network's guide and starter quest (server modules/kastel_guide.gd, views/contacts.gd),
## run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Inert for players: it only answers run_check()
## in a game started with --hood-rp-selftest. Needs a phone in hand (the call_ checks take the free first one).
##
##   guide_engine   the server's own checks on scratch data: the sums come to $1,000, an account is never paid more,
##                  objectives that are off are passed over, players of the short version go on in the right place
##   guide_thread   kastel_thread brings questions and settings; a question gets an answer, a made up option is refused
##   guide_screen   Contacts > KASTEL Network on the open phone: the buttons under the thread and in its menus are
##                  shown, have a size and are on the screen; Back steps up; no key token is left in the words
##   guide_call     the network rings: ANSWER and HANG UP on the game's call page; declined it ends, answered it says
##                  its words and hangs up by itself (no quest, no money)
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["guide_engine", "guide_thread", "guide_screen", "guide_call"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const GAP := 2.2   # longer than the server's own limits (kastel_reply 1 s, the self-test 2 s)

var hood
var net: Node
var _on := false
var _threads: Array = []
var _results: Array = []
var _calls: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("kastel_thread", _keep.bind(_threads))
	net.on("kastel_guide_selftest_result", _keep.bind(_results))
	net.on("call_state", _keep.bind(_calls))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	match check:
		"guide_engine":
			return await _check_engine()
		"guide_thread":
			return await _check_thread()
		"guide_screen":
			return await _check_screen()
		"guide_call":
			return await _check_call()
	return _result("fail", "no guide check named " + check)


# ------------------------------------------------------------------ checks

func _check_engine() -> Dictionary:
	var got := await _ask("kastel_guide_selftest", {}, _results)
	if got.is_empty():
		return _result("fail", "no kastel_guide_selftest_result")
	var problems: Array = []
	var names: Array = []
	for r: Variant in got.get("results", []):
		if r is Dictionary:
			names.append(String(r.get("name", "")))
			if not bool(r.get("ok", false)):
				problems.append("%s: %s" % [r.get("name", ""), r.get("detail", "")])
	if names.size() < 9:
		problems.append("only %d results" % names.size())
	return _verdict(problems, "server checks passed: " + ", ".join(PackedStringArray(names)), got)


func _check_thread() -> Dictionary:
	var first := await _ask("kastel_thread", {}, _threads)
	if not bool(first.get("ok", false)):
		return _result("fail", "kastel_thread refused: %s" % first.get("reason", "no answer"), first)
	var problems: Array = []
	if not bool(first.get("owner", false)):
		problems.append("the phone in hand is not ours")
	if (first.get("msgs", []) as Array).is_empty():
		problems.append("the network wrote nothing")
	var asks := 0
	for group: Variant in first.get("topics", []):
		if group is Dictionary:
			asks += (group.get("asks", []) as Array).size()
	if asks < 5:
		problems.append("only %d questions" % asks)
	if not bool(first.get("done", false)) and (first.get("settings", []) as Array).is_empty():
		problems.append("no calls and tour settings while the tour is open")
	await _wait(GAP)
	var n := _threads.size()
	net.request("kastel_reply", {"option": "ask:kastel"})
	if not await _until(func() -> bool: return _answered(n)):
		problems.append("no answer to a question")
	await _wait(GAP)
	var refused := await _ask("kastel_reply", {"option": "ask:nothing_like_it"}, _threads)
	if bool(refused.get("ok", true)):
		problems.append("a made up question was not refused")
	return _verdict(problems, "%d questions, one asked and answered, a made up one refused" % asks, first)


## Our question, then the network's answer, as the last two texts of a newer thread.
func _answered(from: int) -> bool:
	for i in range(from, _threads.size()):
		var msgs: Array = (_threads[i] as Dictionary).get("msgs", [])
		if msgs.size() >= 2 and bool((msgs[-2] as Dictionary).get("mine", false)) \
				and not bool((msgs[-1] as Dictionary).get("mine", true)):
			return true
	return false


func _check_screen() -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var contacts: Object = Engine.get_meta(&"hood_rp_contacts") if Engine.has_meta(&"hood_rp_contacts") else null
	if phone == null or layout == null or contacts == null:
		return _result("fail", "no built phone, phone layout or Contacts")
	var opened := not bool(phone.get(&"is_open"))
	if opened:
		UIManager.open(&"phone")
	await _wait(0.6)
	var problems: Array = []
	var root := phone as Node
	layout.call(&"open_app", phone, "hood_rp_contacts")
	await _wait(0.3)
	var n := _threads.size()
	contacts.call(&"_open_kastel")
	if not await _until(func() -> bool: return _threads.size() > n and _named(root, "KastelAsk") != null):
		problems.append("no Ask a question button under the thread")
	else:
		await _wait(0.5)
		var tour: Dictionary = _threads[-1]
		await _pressable(_named(root, "KastelAsk"), problems)
		if not (tour.get("settings", []) as Array).is_empty():
			await _pressable(_named(root, "KastelSettings"), problems)
		for o: Variant in tour.get("options", []):
			await _pressable(_button(root, String((o as Dictionary).get("label", ""))), problems)
		for l: Node in root.find_children("*", "Label", true, false):
			if (l as Label).is_visible_in_tree() and ((l as Label).text.contains("{key:") or (l as Label).text.contains("{game:")):
				problems.append("a key token shows: " + (l as Label).text.left(60))
		var group: Dictionary = (tour.get("topics", []) as Array)[0]
		contacts.call(&"_kastel_open_menu", "ask")
		await _wait(0.3)
		for g: Variant in tour["topics"]:
			await _pressable(_button(root, hood.t(String((g as Dictionary)["label"]))), problems)
		contacts.call(&"_kastel_open_menu", "ask:" + String(group["id"]))
		await _wait(0.3)
		for q: Variant in group["asks"]:
			await _pressable(_button(root, hood.t(String((q as Dictionary)["label"]))), problems)
		contacts.call(&"_on_back", null, phone)
		if String(contacts.get(&"_kastel_menu")) != "ask":
			problems.append("Back from the questions does not show the groups")
		contacts.call(&"_on_back", null, phone)
		if String(contacts.get(&"_kastel_menu")) != "" or String(contacts.get(&"_mode")) != "kastel":
			problems.append("Back from the groups does not show the thread")
	var words := String(contacts.call(&"with_keys", "{key:quick} {key:hands_up} {key:voice_ptt} {key:door_lock} {key:give_up} {game:interact} {game:toggle_chat}"))
	if words.contains("{") or words.contains(hood.t("its key")):
		problems.append("a key has no name: " + words)
	phone.call(&"show_page", &"menu")
	if opened:
		UIManager.close(&"phone")
	return _verdict(problems, "the thread, its menus and Back work; keys read: " + words, {})


func _check_call() -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null:
		return _result("fail", "no built phone")
	var opened := not bool(phone.get(&"is_open"))
	if opened:
		UIManager.open(&"phone")
	await _wait(0.6)
	var problems: Array = []
	var ring := await _ring(problems)
	if not ring.is_empty():
		for prop: StringName in [&"_answer_button", &"_hang_button"]:
			await _pressable(phone.get(prop) as Control, problems)
		net.request("call_hangup", {"id": int(ring.get("id", 0))})
		var gone := await _state(int(ring["id"]), "ended")
		if String(gone.get("code", "")) != "declined_self":
			problems.append("declined, it ended as '%s'" % gone.get("code", "nothing"))
	ring = await _ring(problems)
	if not ring.is_empty():
		net.request("call_answer", {"id": int(ring.get("id", 0))})
		var live := await _state(int(ring["id"]), "live")
		if String(live.get("say", "")) == "":
			problems.append("answered, it says nothing (%s)" % live)
		if bool(live.get("routed", false)):
			problems.append("the call put us in a voice channel")
		var over := await _state(int(ring["id"]), "ended", 20.0)
		if String(over.get("code", "")) != "guide":
			problems.append("it did not hang up by itself (%s)" % over.get("code", "nothing"))
	await _wait(0.5)
	if opened and bool(phone.get(&"is_open")):
		UIManager.close(&"phone")
	return _verdict(problems, "declined once, answered once: it said its words and hung up", {})


## Has the network ring us. The ringing call_state, {} with a problem noted when it doesn't come right.
func _ring(problems: Array) -> Dictionary:
	await _wait(GAP)
	var n := _calls.size()
	var got := await _ask("kastel_guide_selftest", {"ring": true}, _results)
	var id := int(got.get("ring", 0))
	if id <= 0:
		problems.append("the network could not ring (no phone in hand, a call already on, or voice calls off)")
		return {}
	for i in range(n, _calls.size()):
		var c: Dictionary = _calls[i]
		if int(c.get("id", 0)) == id and String(c.get("state", "")) == "ringing":
			if String(c.get("role", "")) != "callee" or String(c.get("with", "")) != "KASTEL" or not bool(c.get("guide", false)):
				problems.append("the ringing call is wrong: %s" % c)
			await _wait(0.5)
			return c
	problems.append("no ringing call_state for call %d" % id)
	return {}


# ------------------------------------------------------------------ helpers

func _keep(data: Variant, into: Array) -> void:
	if data is Dictionary:
		into.append((data as Dictionary).duplicate(true))


func _ask(channel: String, data: Dictionary, answers: Array) -> Dictionary:
	var n := answers.size()
	if not net.request(channel, data) or not await _until(func() -> bool: return answers.size() > n):
		return {}
	return answers[n]


func _state(id: int, state: String, seconds := WAIT) -> Dictionary:
	await _until(func() -> bool: return not _find_state(id, state).is_empty(), seconds)
	return _find_state(id, state)


func _find_state(id: int, state: String) -> Dictionary:
	for c: Dictionary in _calls:
		if int(c.get("id", 0)) == id and String(c.get("state", "")) == state:
			return c
	return {}


func _named(root: Node, node_name: String) -> Control:
	for n: Node in root.find_children(node_name, "Control", true, false):
		if (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion():
			return n as Control
	return null


func _button(root: Node, text: String) -> Control:
	for n: Node in root.find_children("*", "Button", true, false):
		if _label_of(n as Button) == text and (n as Button).is_visible_in_tree() and not n.is_queued_for_deletion():
			return n as Control
	return null


## What a button says: its own text, or the kit's label in it (views/phone_row.gd action).
func _label_of(btn: Button) -> String:
	var title := btn.get_node_or_null(^"Title") as Label
	return title.text if btn.text == "" and title != null else btn.text


## Shown, with a size, and on the screen once its list is scrolled to it.
func _pressable(control: Control, problems: Array) -> void:
	if control == null:
		problems.append("a button is missing")
		return
	var what := _label_of(control as Button) if control is Button else String(control.name)
	var at: Node = control.get_parent()
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at is ScrollContainer:
		(at as ScrollContainer).ensure_control_visible(control)
		await get_tree().process_frame
		await get_tree().process_frame
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		problems.append("%s is hidden" % what)
	elif control.size.x < 40.0 or control.size.y < 16.0:
		problems.append("%s is %s big" % [what, control.size])
	elif not control.get_viewport_rect().intersects(control.get_global_rect()):
		problems.append("%s is off the screen" % what)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(cond: Callable, seconds := WAIT) -> bool:
	var left := seconds
	while left > 0.0:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
		left -= 0.1
	return bool(cond.call())


func _verdict(problems: Array, good: String, data: Variant) -> Dictionary:
	if not problems.is_empty():
		return _result("fail", "; ".join(PackedStringArray(problems)), data)
	return _result("pass", good, data)


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
