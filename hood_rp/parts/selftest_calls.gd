extends Node
## Tester checks for HOOD RP phone calls (views/calls.gd, server modules/calls.gd), run by parts/selftest.gd. MIT, by
## Rekington. Design: docs/research/voice_radio_admin.md, part B 7. Same shape as parts/selftest_voice.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server needs features `voice` and `voice_calls` on, and for call_states rp_admin/voice_test.json
## with the tester's account, "call": true and "call_peer": "auto_answer"
## ({"account": "test:hood-rp-tester", "offset_m": 10, "offsets_m": [10, 60], "call": true, "call_peer": "auto_answer"}).
##
## Every check first makes sure we carry a phone with a number (calls refuse "no_signal" without one, the same for
## players): phone_info, and when the server says the free first phone still waits (own_state "first"), phone_buy,
## the same request as the Phone counter window (parts/phone_item.gd). A phone of ours that is not carried ("lost")
## is only replaced at the bank or a hardware store for cash, so that fails with the reason.
##
## Checks (CHECKS, in this order):
##   call_self_refused  call_state gives the number in our hand; dialing it is refused with code "self".
##   call_ring_gap      the server's own check (call_selftest): one account rings one number once per 30 s, other numbers
##                      and other accounts are free.
##   call_no_answer     dialing 555-0000 (never issued: numbers start at 555-0100) answers code "out".
##   call_states        dialing the server's test line 555-0099 rings (role caller), is answered by itself within
##                      8 s, the answer says we are in the call's voice channel (routed), every one of 30 test packets
##                      that comes back by the voice echo has the CALL bit (some get lost on the way: the loss is in
##                      the detail, only none at all fails), hanging up ends it (code hung_up) and call_state is idle
##                      again, not routed. Packets sent after the hang up are counted in data (call_bit_after): 0 once
##                      the voice echo follows the call instead of the file's "call" flag.
##   call_contacts_sections  Contacts' home screen (views/contacts.gd home_rows) starts with the five sections in
##                      order: Recent, Your Friends, Your Gang, KASTEL Network, KASTEL Detection Firmware, and has no
##                      Players row (how many are online comes from calling the firmware, v0.2.105).
##   call_texts_no_calls Texts has no calling left: no dial pad or call functions on views/texts.gd, and its inbox drew
##                      no Call row.
##   call_gang_no_number Calling a gang member by key never puts a phone number in what the client gets: every
##                      call_state of the attempt (and the Recent rows of gang calls) is scanned for a 555-xxxx number
##                      other than our own line field. In a gang with another member: dials them (hangs up if it
##                      rings). Otherwise: dials a key that is nobody and expects a refusal without a number.
##   call_firmware_count Calling the KASTEL Detection Firmware (KDF) is a real call: it rings (ringing, role caller,
##                      firmware, with KDF), connects within 8 s (live, not in a voice channel, its spoken line `say`
##                      and a count of at least 1: us), then hangs up by itself within 20 s: ended, code firmware,
##                      the same count, and the count in its text.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["call_self_refused", "call_ring_gap", "call_no_answer", "call_states", "call_contacts_sections", "call_texts_no_calls",
	"call_gang_no_number", "call_firmware_count"]
const SECTION_TITLES := ["Recent", "Your Friends", "Your Gang", "KASTEL Network", "KASTEL Detection Firmware"]
const FIRMWARE_LINE := "KDF"
const SELFTEST_ARG := "--hood-rp-selftest="
const UNUSED_NUMBER := "555-0000"
const TEST_NUMBER := "555-0099"       # modules/calls.gd TEST_NUMBER
const CODEC_TEST := 255
const ROUTE_CALL := 4
const ROUTE_ECHO_TEST := 8
const SEND := 30          # some get lost on the way: the CALL mark is judged on the ones that came back
const SEND_AFTER := 10    # after the hang up
const PAYLOAD := 200
const GAP := 0.35                     # between call requests (the server takes one per 250 ms)

var hood
var net: Node
var _on := false
var _states: Array = []               # every call_state from the server, in order
var _phone_infos: Array = []          # every phone_info from the server, in order
var _phone_results: Array = []        # every phone_result from the server, in order
var _gang_states: Array = []          # every gang_state from the server, in order
var _recents: Array = []              # every contacts_recent from the server, in order
var _phone_line := ""                 # the number in our hand once _phone_ready found or got it
var _echoes: Array = []               # [{seq, route}]
var _hooked_voice := false
var _seq := 50000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("call_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("phone_info", func(d: Variant) -> void:
			if d is Dictionary:
				_phone_infos.append((d as Dictionary).duplicate(true)))
		net.on("phone_result", func(d: Variant) -> void:
			if d is Dictionary:
				_phone_results.append((d as Dictionary).duplicate(true)))
		net.on("gang_state", func(d: Variant) -> void:
			if d is Dictionary:
				_gang_states.append((d as Dictionary).duplicate(true)))
		net.on("contacts_recent", func(d: Variant) -> void:
			if d is Dictionary:
				_recents.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"call_self_refused":
			return await _check_self()
		"call_ring_gap":
			return await _check_ring_gap()
		"call_no_answer":
			return await _check_no_answer()
		"call_states":
			return await _check_states()
		"call_contacts_sections":
			return _check_sections()
		"call_texts_no_calls":
			return _check_texts_no_calls()
		"call_gang_no_number":
			return await _check_gang_no_number()
		"call_firmware_count":
			return await _check_firmware()
	return _fail("no calls check named " + check)


# ------------------------------------------------------------------ checks

func _check_ring_gap() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _skip(off)
	var got: Array = []
	net.on("call_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			got.append(d))
	await _wait(GAP)
	net.request("call_selftest", {})
	var waited := 0.0
	while got.is_empty() and waited < 10.0:
		await _wait(0.1)
		waited += 0.1
	if got.is_empty():
		return _fail("no call_selftest_result within 10 s")
	var d: Dictionary = got[0]
	return _pass("one ring per number per 30 s", d) if bool(d.get("ok", false)) else _fail(str(d.get("results", [])), d)


func _check_self() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var no_phone := await _phone_ready()
	if no_phone != "":
		return _fail(no_phone)
	var idle := await _ask_state()
	var line := String(idle.get("line", ""))
	var data := {"state": idle}
	if idle.is_empty():
		return _fail("no call_state answer within 10 s", data)
	if line == "":
		return _fail("the server says we hold no phone with a number (call_state line is empty)", data)
	await _wait(GAP)
	var got := await _dial(line, ["refused", "ended", "ringing"])
	data["answer"] = got
	if String(got.get("state", "")) == "ringing":
		await _hang_up(int(got.get("id", 0)))
		return _fail("calling our own number %s rang" % line, data)
	if String(got.get("code", "")) != "self":
		return _fail("calling our own number %s answered %s / %s, expected refused / self" % [line,
			got.get("state", "nothing"), got.get("code", "")], data)
	return _pass("calling our own number %s was refused: %s" % [line, got.get("text", "")], data)


func _check_no_answer() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var no_phone := await _phone_ready()
	if no_phone != "":
		return _fail(no_phone)
	await _wait(GAP)
	var got := await _dial(UNUSED_NUMBER, ["refused", "ended", "ringing"])
	var data := {"answer": got}
	if String(got.get("state", "")) == "ringing":
		await _hang_up(int(got.get("id", 0)))
		return _fail("%s (never issued) rang" % UNUSED_NUMBER, data)
	if String(got.get("code", "")) != "out":
		return _fail("%s answered %s / %s, expected code out" % [UNUSED_NUMBER, got.get("state", "nothing"),
			got.get("code", "")], data)
	return _pass("%s: %s" % [UNUSED_NUMBER, got.get("text", "")], data)


func _check_states() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var no_phone := await _phone_ready()
	if no_phone != "":
		return _fail(no_phone)
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail("voice is not on for us (no voice hello answer with on within 20 s)")
	await _wait(GAP)
	var data := {}
	var ring := await _dial(TEST_NUMBER, ["ringing", "refused", "ended"])
	data["dial"] = ring
	if String(ring.get("state", "")) != "ringing":
		return _fail("the test line %s answered %s / %s, not ringing (needs \"call_peer\": \"auto_answer\" for this "
			% [TEST_NUMBER, ring.get("state", "nothing"), ring.get("code", "")] + "account in rp_admin/voice_test.json)",
			data)
	if String(ring.get("role", "")) != "caller":
		return _fail("ringing, but as role %s" % ring.get("role", "?"), data)
	var id := int(ring.get("id", 0))
	var live := await _next_state(["live", "ended"], 8.0, id)
	data["live"] = live
	if String(live.get("state", "")) != "live":
		return _fail("the test line did not answer within 8 s (%s)" % live.get("code", "no news"), data)
	var problems: Array = []
	if not bool(live.get("routed", false)):
		problems.append("the answer says we are not in the call's voice channel")
	_echoes.clear()
	var first := _seq
	for _i in SEND:
		voice.call(&"test_send", _next_seq(), _pattern(PAYLOAD))
		await _wait(0.1)
	await _wait(1.0)
	var back := _count_back(first, SEND, ROUTE_ECHO_TEST)
	var with_call := _count_back(first, SEND, ROUTE_ECHO_TEST | ROUTE_CALL)
	var loss := "%d of %d packets lost" % [SEND - back, SEND]
	data["sent"] = SEND
	data["back"] = back
	data["call_bit"] = with_call
	if back == 0:
		problems.append("no test packet came back, so the CALL bit can't be judged (%s)" % loss)
	elif with_call < back:
		problems.append("only %d of the %d packets that came back carried the CALL bit (%s; the server's voice_test.json "
			% [with_call, back, loss] + "needs \"call\": true)")
	await _wait(GAP)
	var ended := await _hang_up(id)
	data["hang_up"] = ended
	if String(ended.get("state", "")) != "ended" or String(ended.get("code", "")) != "hung_up":
		problems.append("hanging up answered %s / %s, expected ended / hung_up" % [ended.get("state", "nothing"),
			ended.get("code", "")])
	await _wait(GAP)
	var idle := await _ask_state()
	data["after"] = idle
	if String(idle.get("state", "")) != "idle" or bool(idle.get("routed", true)):
		problems.append("after the hang up call_state is %s (routed %s), expected idle and not routed" % [
			idle.get("state", "nothing"), idle.get("routed", "?")])
	_echoes.clear()
	first = _seq
	for _i in SEND_AFTER:
		voice.call(&"test_send", _next_seq(), _pattern(PAYLOAD))
		await _wait(0.1)
	await _wait(1.0)
	data["call_bit_after"] = _count_back(first, SEND_AFTER, ROUTE_ECHO_TEST | ROUTE_CALL)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("rang, answered, all %d packets that came back routed CALL, ended on hang up; %s" % [back, loss], data)


func _check_sections() -> Dictionary:
	if not net.active:
		return _fail("RP is not active")
	var contacts: Object = Engine.get_meta(&"hood_rp_contacts") if Engine.has_meta(&"hood_rp_contacts") else null
	if contacts == null or not contacts.has_method(&"home_rows"):
		return _fail("the Contacts view (views/contacts.gd) is missing or has no home_rows()")
	var rows: Array = contacts.call(&"home_rows")
	var data := {"rows": rows}
	# G9 puts the Snap phone row above the sections on purpose (views/contacts.gd _this_phone_row)
	if not rows.is_empty() and String(rows[0]).to_lower() == "snap phone":
		rows = rows.slice(1)
	if rows.size() < SECTION_TITLES.size():
		return _fail("Contacts drew %d rows, expected the %d sections first" % [rows.size(), SECTION_TITLES.size()], data)
	for i in SECTION_TITLES.size():
		if String(rows[i]) != String(SECTION_TITLES[i]):
			return _fail("Contacts row %d is %s, expected %s (order: %s)" % [i + 1, rows[i], SECTION_TITLES[i],
				", ".join(SECTION_TITLES)], data)
	if rows.has("Players"):
		return _fail("Contacts still has the Players row (players online come from the KASTEL Detection Firmware now)", data)
	if not bool(contacts.call(&"is_kastel_contact", "kastel")) or bool(contacts.call(&"is_kastel_contact", "friends")):
		return _fail("is_kastel_contact is wrong for kastel / friends", data)
	return _pass("sections in order: %s" % ", ".join(rows.slice(0, SECTION_TITLES.size())), data)


func _check_texts_no_calls() -> Dictionary:
	if not net.active:
		return _fail("RP is not active")
	var texts: Object = Engine.get_meta(&"hood_rp_texts") if Engine.has_meta(&"hood_rp_texts") else null
	if texts == null:
		return _fail("the Texts view (views/texts.gd) is missing")
	var left: Array = []
	for m: String in ["_dial_pad", "_dial_key", "_fill_dial", "_call", "_calls"]:
		if texts.has_method(m):
			left.append(m)
	var rows: Array = texts.call(&"inbox_rows") if texts.has_method(&"inbox_rows") else []
	var data := {"methods_left": left, "inbox_rows": rows}
	if not left.is_empty():
		return _fail("Texts still has call code: %s" % ", ".join(left), data)
	for r: Variant in rows:
		if String(r).strip_edges().to_lower() == "call":
			return _fail("the Texts inbox drew a Call row", data)
	if not texts.has_method(&"inbox_rows"):
		return _fail("views/texts.gd has no inbox_rows()", data)
	return _pass("Texts has no dial pad or call rows (inbox rows: %s)" % ", ".join(rows), data)


func _check_gang_no_number() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var no_phone := await _phone_ready()
	if no_phone != "":
		return _fail(no_phone)
	var data := {}
	var key := ""
	var nick := ""
	if net.feature_on("gangs"):
		var n := _gang_states.size()
		net.request("gang", {"op": "state"})
		var end := Time.get_ticks_msec() + 8000
		while n >= _gang_states.size() and Time.get_ticks_msec() <= end:
			await _wait(0.1)
		var state: Dictionary = _gang_states[_gang_states.size() - 1] if not _gang_states.is_empty() else {}
		data["gang_number_leak"] = _numbers_in(state, "")
		for row: Variant in state.get("members", []):
			if row is Dictionary and not bool((row as Dictionary).get("me", false)):
				key = String((row as Dictionary).get("key", ""))
				nick = String((row as Dictionary).get("name", ""))
				break
	var bogus := key == ""
	await _wait(GAP if bogus else 5.5)   # a real member: past the server's one ringing call per 5 s
	var from := _states.size()
	if not net.request("call_dial", {"gang": key if not bogus else "m0"}):
		return _fail("could not send call_dial", data)
	var first := await _answer(["ringing", "refused", "ended"], from, 10.0, -1)
	data["answer"] = first
	if first.is_empty():
		return _fail("no call_state within 10 s", data)
	if String(first.get("state", "")) == "ringing":
		await _wait(GAP)
		await _hang_up(int(first.get("id", 0)))
	await _wait(0.5)
	var leaks: Array = []
	for i in range(from, _states.size()):
		leaks.append_array(_numbers_in(_states[i], String((_states[i] as Dictionary).get("line", ""))))
	# the Recent rows of gang calls: never a number
	var rn := _recents.size()
	net.request("contacts_recent", {})
	var end2 := Time.get_ticks_msec() + 5000
	while rn >= _recents.size() and Time.get_ticks_msec() <= end2:
		await _wait(0.1)
	if rn < _recents.size():
		for row: Variant in (_recents[_recents.size() - 1] as Dictionary).get("rows", []):
			if row is Dictionary and String((row as Dictionary).get("gang", "")) != "":
				leaks.append_array(_numbers_in(row, ""))
	leaks.append_array(data.get("gang_number_leak", []))
	data["leaks"] = leaks
	if not leaks.is_empty():
		return _fail("a gang call put a number in the client's data: %s" % ", ".join(leaks), data)
	if bogus:
		if String(first.get("state", "")) != "refused":
			return _fail("dialing a gang key that is nobody answered %s, expected refused" % first.get("state", ""), data)
		return _pass("no other gang member to call: a bad key was refused (%s) with no number anywhere" %
			first.get("code", ""), data)
	var with := String(first.get("with", ""))
	if String(first.get("state", "")) == "ringing" and not with.begins_with("gang:"):
		return _fail("the ringing call names the callee as %s, expected gang:<key>" % with, data)
	return _pass("called %s by key: %s / %s, no number in any call_state" % [nick, first.get("state", ""),
		first.get("code", "")], data)


func _check_firmware() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var no_phone := await _phone_ready()
	if no_phone != "":
		return _fail(no_phone)
	await _wait(GAP)
	var n := _states.size()
	var ring := await _dial(FIRMWARE_LINE, ["ringing", "ended", "refused"])
	var data := {"dial": ring}
	if ring.is_empty():
		return _fail("no call_state within 10 s", data)
	if String(ring.get("state", "")) != "ringing":
		return _fail("the firmware did not ring: %s / %s: %s" % [ring.get("state", ""), ring.get("code", ""),
			ring.get("text", "")], data)
	if String(ring.get("role", "")) != "caller" or not bool(ring.get("firmware", false)) 			or String(ring.get("with", "")) != FIRMWARE_LINE:
		return _fail("the ringing call is not ours to the firmware (role %s, firmware %s, with %s)" % [
			ring.get("role", ""), str(ring.get("firmware", false)), ring.get("with", "")], data)
	var id := int(ring.get("id", 0))
	var live := await _answer(["live", "ended"], n, 8.0, id)
	data["live"] = live
	if String(live.get("state", "")) != "live":
		return _fail("the firmware did not connect within 8 s (%s)" % live.get("code", "no news"), data)
	if bool(live.get("routed", false)):
		return _fail("the firmware call put us in a voice channel", data)
	var count: Variant = live.get("count")
	if not (count is int or count is float) or int(count) < 1:
		await _hang_up(id)
		return _fail("the firmware's count is %s, expected at least 1 (we are online)" % str(count), data)
	if String(live.get("say", "")) == "":
		await _hang_up(id)
		return _fail("the firmware connected but says nothing (no say)", data)
	var got := await _answer(["ended"], n, 20.0, id)
	data["ended"] = got
	if got.is_empty():
		await _hang_up(id)
		return _fail("the firmware did not hang up by itself within 20 s", data)
	if String(got.get("code", "")) != "firmware":
		return _fail("the firmware call ended %s: %s" % [got.get("code", ""), got.get("text", "")], data)
	if int(got.get("count", -1)) != int(count):
		return _fail("the hang up says count %s, the call said %d" % [str(got.get("count")), int(count)], data)
	if not String(got.get("text", "")).contains(str(int(count))):
		return _fail("the firmware's text does not say the count %d: %s" % [int(count), got.get("text", "")], data)
	return _pass("rang, connected, said: %s (count %d), hung up: %s" % [live.get("say", ""), int(count),
		got.get("text", "")], data)


## Every 555-xxxx number in a value (dictionaries and arrays walked), except `own` (our own line).
func _numbers_in(value: Variant, own: String) -> Array:
	var found: Array = []
	if value is Dictionary:
		for k: Variant in value:
			found.append_array(_numbers_in((value as Dictionary)[k], own))
	elif value is Array:
		for v: Variant in value:
			found.append_array(_numbers_in(v, own))
	elif value is String:
		var re := RegEx.create_from_string("555-?\\d{4}")
		for m: RegExMatch in re.search_all(String(value)):
			var hit := m.get_string()
			if hit != own and hit.replace("-", "") != own.replace("-", ""):
				found.append(hit)
	return found


# ------------------------------------------------------------------ helpers

func _off_reason() -> String:
	if not net.active:
		return "RP is not active"
	if not net.feature_on("voice_calls") or not net.feature_on("voice"):
		return "calls are off on the server (features voice %s, voice_calls %s)" % [
			"on" if net.feature_on("voice") else "off", "on" if net.feature_on("voice_calls") else "off"]
	return ""


## "" once we carry a phone with a number, else why not. Takes the free first phone when it still waits.
func _phone_ready() -> String:
	if _phone_line != "":
		return ""
	var info := await _ask_phone()
	if info.is_empty():
		return "no phone_info answer within 10 s"
	if not bool(info.get("ok", false)):
		return "phone_info refused: %s" % info.get("reason", "")
	_phone_line = String(info.get("in_hand", ""))
	if _phone_line != "":
		return ""
	var own_state := String(info.get("own_state", ""))
	if own_state != "first":
		return "we carry no phone with a number (own number %s, own_state %s); only the free first phone is taken here" % [
			info.get("own", ""), own_state]
	await _wait(GAP)
	var n := _phone_results.size()
	if not net.request("phone_buy", {}):
		return "could not send phone_buy"
	var got := {}
	var end := Time.get_ticks_msec() + 10000
	while got.is_empty() and Time.get_ticks_msec() <= end:
		while n < _phone_results.size():
			var d: Dictionary = _phone_results[n]
			n += 1
			if String(d.get("action", "")) == "buy":
				got = d
				break
		if got.is_empty():
			await _wait(0.1)
	if got.is_empty():
		return "no answer to phone_buy (the free first phone) within 10 s"
	if not bool(got.get("ok", false)):
		return "the free first phone was refused: %s" % got.get("reason", "")
	await _wait(GAP)
	info = await _ask_phone()
	_phone_line = String(info.get("in_hand", ""))
	if _phone_line == "":
		return "took the free first phone (%s) but phone_info still shows none in hand" % got.get("number", "")
	return ""


func _ask_phone() -> Dictionary:
	var n := _phone_infos.size()
	if not net.request("phone_info", {}):
		return {}
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() <= end:
		if n < _phone_infos.size():
			return _phone_infos[n]
		await _wait(0.1)
	return {}


## Sends call_dial and waits for the first call_state with one of these states.
func _dial(to: String, states: Array) -> Dictionary:
	var n := _states.size()
	if not net.request("call_dial", {"to": to}):
		return {}
	return await _answer(states, n, 10.0, -1)


func _hang_up(id: int) -> Dictionary:
	var n := _states.size()
	net.request("call_hangup", {"id": id})
	return await _answer(["ended", "idle"], n, 10.0, -1)


func _ask_state() -> Dictionary:
	var n := _states.size()
	net.request("call_state", {})
	return await _answer(["idle", "ringing", "live"], n, 10.0, -1)


func _next_state(states: Array, seconds: float, id: int) -> Dictionary:
	return await _answer(states, _states.size(), seconds, id)


## The first call_state after index `from` whose state is in `states` (and id, when id >= 0), or {} after `seconds`.
## Already-arrived states count: the search starts at `from`, not at the time of the call.
func _answer(states: Array, from: int, seconds: float, id: int) -> Dictionary:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var i := from
	while Time.get_ticks_msec() <= end:
		while i < _states.size():
			var d: Dictionary = _states[i]
			i += 1
			if states.has(String(d.get("state", ""))) and (id < 0 or int(d.get("id", 0)) == id):
				return d
		await _wait(0.1)
	return {}


func _voice_ready() -> Object:
	var voice := _voice()
	if voice == null:
		return null
	if not _hooked_voice:
		_hooked_voice = true
		voice.connect(&"echo_received", _on_echo)
	var end := Time.get_ticks_msec() + 20000
	while not bool(voice.call(&"is_on")):
		if Time.get_ticks_msec() > end:
			return null
		await _wait(0.25)
	return voice


func _voice() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("voice") if views is Dictionary else null


func _on_echo(_speaker: int, seq: int, _codec: int, route: int, _payload: PackedByteArray) -> void:
	_echoes.append({"seq": seq, "route": route})


## How many of the packets [first, first + count) came back with all of these route bits (a packet counts once).
func _count_back(first: int, count: int, bits: int) -> int:
	var seen := {}
	for e: Dictionary in _echoes:
		var at := (int(e["seq"]) - first) & 0xFFFF
		if at < count and (int(e["route"]) & bits) == bits:
			seen[at] = true
	return seen.size()


func _next_seq() -> int:
	var s := _seq
	_seq = (_seq + 1) & 0xFFFF
	return s


func _pattern(size: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size)
	for i in size:
		out[i] = (i * 13) & 0xFF
	return out


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
