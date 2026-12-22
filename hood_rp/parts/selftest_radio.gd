extends Node
## Tester checks for the HOOD RP police and EMS radio (views/radio.gd, parts/voice.gd, server modules/radio.gd and
## modules/voice.gd), run by parts/selftest.gd. MIT, by Rekington. Design: docs/research/voice_radio_admin.md part B 7.
##
## Inert for players: it only answers run_check(), which the selftest calls when the game was started with
## --hood-rp-selftest; it listens to the server's radio messages only then. Needs the server features voice and
## voice_radio; the echo checks need rp_admin/voice_test.json for the tester's account with a "radio" field ("test",
## "*" or a channel id such as "pd_dispatch"). Officer mode (--hood-rp-selftest-mode=officer, run_tester.py
## --officer) also needs the police feature: the checks put the tester on police duty and back off at the end.
##
## Checks (CHECKS, in this order):
##   radio_channels_by_duty  officer mode: on police duty the radio window's state lists exactly Police Dispatch,
##                           Tac 1, Tac 2 and Joint (no EMS), talking on Dispatch, a serial from 5001 up (the radio
##                           is issued if the tester has none). Normal mode: no working radio, no channels, and
##                           GET RADIO (op issue) is refused.
##   radio_echo              officer mode: 20 test packets with the radio flag come back from the server's virtual
##                           listener (60 m away) with route RADIO (at least 17) and the voice id of the server's "who is
##                           talking" notice, which has a callsign and says nothing of our peer. Normal mode: skipped (no
##                           channel to talk on).
##   radio_hud_callsign      officer mode: while 10 radio test packets go out, the voice HUD (views/voice_hud.gd)
##                           shows our route as RADIO + the channel, and the echoed radio voice as a line with the
##                           channel and our callsign ("Dispatch: Lt-239"). Normal mode: skipped.
##   radio_tx_refused        talking on a channel you are not in is refused: officer mode: tuning TALK to EMS on a
##                           police radio is refused (not_allowed); then off duty the radio drops every channel and 15
##                           radio packets come back without RADIO. Normal mode: tuning is refused (no_radio) and 15
##                           radio packets come back without RADIO.
##   radio_stolen_engine     (B6) both modes: the server's own checks on scratch data (modules/radio.gd run_selftest)
##                           all ran and pass (ENGINE_CHECKS): a thief hears police and no gang, a gang's radio keeps
##                           to its gang in an officer's hands, a new frequency cuts off everyone outside the network
##                           (Joint too, also after a reload) and keeps its members, KILL is for good, a search takes
##                           nothing and SEIZE moves the radio to the officer.
##   radio_window_networks   both modes: the radio window (F2), fed made up states: a stolen police radio with a second
##                           radio shows its channels and a USE button, a cut off one shows NO SIGNAL, all really on
##                           screen (visible, with a size).
##   radio_ems_returned      (J96) officer mode, at the bank: joins EMS (left again at the end when we were not in it), goes
##                           on EMS duty, GET RADIO, then off duty: no EMS radio is left in our pockets. Again, but ending
##                           the duty by leaving EMS (only when the check joined it). Skipped when EMS is off, refuses us
##                           or we are not at the bank.
##   radio_missing_page      officer mode, on duty: the Police app's Missing radios page opens, the server answers it
##                           with rows that name no holder, and the New radio frequency row and a test row with its
##                           KILL really show on the open phone (visible, with a size, on its screen); one tap on New
##                           radio frequency only asks to confirm; pressing KILL reaches the server, which refuses the
##                           made up serial. Normal mode: skipped.
##   radio_kill_refused      both modes, off duty (radio_tx_refused leaves us there): the missing list, KILL and the
##                           police and EMS new frequency are refused by the server.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns the selftest's own result shape
## {status: "pass" | "fail" | "skip", detail, data}.

const CHECKS := ["radio_channels_by_duty", "radio_echo", "radio_hud_callsign", "radio_stolen_engine",
	"radio_window_networks",
	"radio_missing_page", "radio_tx_refused", "radio_kill_refused",
	"radio_ems_returned"]
const ENGINE_CHECKS := ["police_not_thieves", "theft_recorded", "thief_hears_police", "thief_needs_no_gang",
	"off_duty_keeps_it", "officer_leaves_keeps_it", "save_load_stolen", "kill_permanent", "back_in_service",
	"member_hears_gang", "gang_radio_keeps_gang", "pick_a_radio", "old_radio_bound", "frequency_cuts_thief",
	"frequency_keeps_members", "frequency_cooldown", "frequency_after_reload", "frequency_stored_radio",
	"ems_radio_returned", "ems_stolen_stays_lost", "ems_ex_member_own_only",
	"street_perk_engineering", "street_perk_own_channel", "street_perk_police_ends_it",
	"gang_frequency", "search_takes_nothing", "gang_radio_no_crime", "seize_moves_it",
	"missing_after_report", "report_found_again", "copies_go_dead"]
const POLICE_APP := "hood_rp_police"
const NO_SUCH_SERIAL := 1         # radio serials start at 5001: no real radio can be killed by the check
const HUD_META := &"hood_rp_voice_hud"
const HUD_SEND := 10
const SELFTEST_ARG := "--hood-rp-selftest="
const MODE_ARG := "--hood-rp-selftest-mode="
const CHANNEL := "radio"
const POLICE_CHANNELS := ["pd_dispatch", "pd_tac1", "pd_tac2", "joint"]
const EMS_RADIO := "hood_rp_radio_ems"
const FIRST_SERIAL := 5001
const CODEC_TEST := 255
const FLAG_RADIO := 1
const ROUTE_RADIO := 2
const ROUTE_ECHO_TEST := 8
const ECHO_SEND := 20
const ECHO_NEED := 17
const REFUSED_SEND := 15
const PAYLOAD := 300
const WAIT_AFTER := 1.5

var hood
var net: Node
var _on := false
var _mode := "normal"
var _states: Array = []      # every radio_state, in order
var _results: Array = []     # every radio_result
var _talks: Array = []       # every radio_talk
var _echoes: Array = []      # [{speaker, seq, codec, route}]
var _engine: Array = []      # every radio_selftest_result
var _missing: Array = []     # every police_radios
var _police: Array = []      # every police_result
var _ems: Array = []         # every ems_result
var _ems_states: Array = []  # every ems_state
var _hooked := false
var _seq := 50000            # radio test packets use their own seq range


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
			_states.append((d as Dictionary).duplicate(true)))
	net.on("radio_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("radio_talk", func(d: Variant) -> void:
		if d is Dictionary:
			_talks.append((d as Dictionary).duplicate(true)))
	net.on("radio_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("police_radios", func(d: Variant) -> void:
		if d is Dictionary:
			_missing.append((d as Dictionary).duplicate(true)))
	net.on("ems_result", func(d: Variant) -> void:
		if d is Dictionary:
			_ems.append((d as Dictionary).duplicate(true)))
	net.on("ems_state", func(d: Variant) -> void:
		if d is Dictionary:
			_ems_states.append((d as Dictionary).duplicate(true)))
	net.on("police_result", func(d: Variant) -> void:
		if d is Dictionary:
			_police.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not net.feature_on("voice_radio"):
		return _fail("the voice_radio feature is off on this server")
	match check:
		"radio_channels_by_duty":
			return await _check_channels()
		"radio_echo":
			return await _check_echo()
		"radio_hud_callsign":
			return await _check_hud_callsign()
		"radio_tx_refused":
			return await _check_refused()
		"radio_stolen_engine":
			return await _check_stolen_engine()
		"radio_window_networks":
			return await _check_window_networks()
		"radio_missing_page":
			return await _check_missing_page()
		"radio_kill_refused":
			return await _check_kill_refused()
		"radio_ems_returned":
			return await _check_ems_returned()
	return _fail("no radio check named " + check)


# ------------------------------------------------------------------ checks

func _check_channels() -> Dictionary:
	if _mode == "officer":
		if not net.feature_on("police"):
			return _fail("the police feature is off on this server")
		var st: Dictionary = await _ensure_police_radio()
		var ids := _channel_ids(st)
		var data := {"state": st, "inventory_radios": _carried_radios()}
		var problems: Array = []
		if not bool(st.get("on", false)):
			problems.append("no working radio on police duty (why: %s, duty: %s)" % [st.get("why", "?"), st.get("duty", "?")])
		if ids != POLICE_CHANNELS:
			problems.append("channels are [%s], expected [%s]" % [", ".join(PackedStringArray(ids)),
				", ".join(PackedStringArray(POLICE_CHANNELS))])
		if String(st.get("kind", "")) != "police":
			problems.append("radio kind is '%s', expected police" % String(st.get("kind", "")))
		if int(st.get("serial", 0)) < FIRST_SERIAL:
			problems.append("serial %d is below %d" % [int(st.get("serial", 0)), FIRST_SERIAL])
		if String(st.get("tx", "")) != "pd_dispatch":
			problems.append("talk channel is '%s', expected pd_dispatch" % String(st.get("tx", "")))
		if not problems.is_empty():
			return _fail("; ".join(problems), data)
		return _pass("on police duty: police radio #%d, channels %s, talking on Dispatch, callsign %s" % [
			int(st.get("serial", 0)), ", ".join(PackedStringArray(ids)), String(st.get("callsign", ""))], data)
	var st2: Dictionary = await _request_state()
	if st2.is_empty():
		return _fail("the server did not answer radio {op: state}")
	var n := _results.size()
	net.request(CHANNEL, {"op": "issue"})
	var res: Dictionary = await _result_after("issue", n, 10.0)
	var data2 := {"state": st2, "issue": res}
	var problems2: Array = []
	if bool(st2.get("on", false)) or not _channel_ids(st2).is_empty():
		problems2.append("a player off duty has a working radio or channels: %s" % ", ".join(PackedStringArray(_channel_ids(st2))))
	if res.is_empty():
		problems2.append("no answer to GET RADIO")
	elif bool(res.get("ok", false)):
		problems2.append("GET RADIO gave a radio to a player who is not on duty")
	if not problems2.is_empty():
		return _fail("; ".join(problems2), data2)
	return _pass("not on duty: no radio, no channels, GET RADIO refused (%s)" % String(res.get("text", "")), data2)


func _check_echo() -> Dictionary:
	if _mode != "officer":
		return _skip("needs officer mode (a player off duty has no channel to talk on)")
	var st: Dictionary = await _ensure_police_radio()
	if not bool(st.get("on", false)) or String(st.get("tx", "")) == "":
		return _fail("no working police radio with a talk channel", {"state": st})
	if String(st.get("tx_block", "")) != "":
		return _fail("the server blocks talking: %s" % String(st.get("tx_block", "")), {"state": st})
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail(_why_voice_not_ready())
	var ack: Variant = voice.get(&"hello_ack")
	if not ack is Dictionary or not (ack as Dictionary).has("test"):
		return _fail("the server's voice is not in echo mode for this account (rp_admin/voice_test.json)", {"hello": ack})
	net.request("voice", {"op": "test", "offset_m": 60})   # out of earshot: only the radio reaches the listener
	await _wait(0.8)   # any earlier floor on the channel has ended
	_echoes.clear()
	var talks_from := _talks.size()
	var me := multiplayer.get_unique_id()
	var sent := 0
	for _i in ECHO_SEND:
		var seq := _next_seq()
		if bool(voice.call(&"test_send", seq, _pattern(seq), CODEC_TEST, FLAG_RADIO)):
			sent += 1
		await _wait(0.1)
	await _wait(WAIT_AFTER)
	net.request("voice", {"op": "test", "offset_m": 10})
	var talk := {}
	for i in range(talks_from, _talks.size()):
		var t: Dictionary = _talks[i]
		if bool(t.get("own", false)) and bool(t.get("on", false)):
			talk = t
			break
	var radio_back := 0
	for e: Dictionary in _echoes:
		var route := int(e["route"])
		if (route & ROUTE_RADIO) != 0 and (route & ROUTE_ECHO_TEST) != 0 and int(e["speaker"]) == int(talk.get("talker", 0)):
			radio_back += 1
	var data := {"sent": sent, "back": _echoes.size(), "radio_back": radio_back, "talk": talk, "state": st,
		"routes": _echoes.map(func(e: Dictionary) -> int: return int(e["route"])).slice(0, 5)}
	var problems: Array = []
	if sent != ECHO_SEND:
		problems.append("only %d of %d radio packets could be sent" % [sent, ECHO_SEND])
	if radio_back < ECHO_NEED:
		problems.append("only %d of %d came back with route RADIO and the talker's id (need %d; voice_test.json needs \"radio\": \"test\" and 60 in offsets_m)" % [
			radio_back, ECHO_SEND, ECHO_NEED])
	if talk.is_empty():
		problems.append("no radio_talk notice of our own")
	elif int(talk.get("talker", 0)) >= 0 or talk.has("peer") or str(talk).contains(str(me)):
		problems.append("the radio tells who carries it: %s" % str(talk))
	elif String(talk.get("callsign", "")) == "":
		problems.append("the radio_talk notice has no callsign")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%d of %d came back on the radio (%s), callsign %s" % [radio_back, ECHO_SEND, String(st.get("tx", "")),
		String(talk.get("callsign", ""))], data)


func _check_hud_callsign() -> Dictionary:
	if _mode != "officer":
		return _skip("needs officer mode (a player off duty has no channel to talk on)")
	var hud: Object = Engine.get_meta(HUD_META) if Engine.has_meta(HUD_META) else null
	if hud == null or not is_instance_valid(hud) or not hud.has_method(&"snapshot"):
		return _fail("views/voice_hud.gd is not loaded")
	var st: Dictionary = await _ensure_police_radio()
	var callsign := String(st.get("callsign", ""))
	if not bool(st.get("on", false)) or String(st.get("tx", "")) == "" or callsign == "":
		return _fail("no working police radio with a talk channel and a callsign", {"state": st})
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail(_why_voice_not_ready())
	await _wait(0.8)   # the floor of radio_echo has ended
	var radio_route := 0
	var with_callsign := 0
	var line := ""
	var samples: Array = []
	for _i in HUD_SEND:
		var seq := _next_seq()
		voice.call(&"test_send", seq, _pattern(seq), CODEC_TEST, FLAG_RADIO)
		await _wait(0.1)
		var snap: Dictionary = hud.call(&"snapshot")
		if String(snap.get("route", "")).begins_with("RADIO"):
			radio_route += 1
		for l: Variant in snap.get("lines", []):
			if String(l).contains(callsign) and String(l).contains(":"):
				with_callsign += 1
				line = String(l)
				break
		if samples.size() < 3:
			samples.append(snap)
	await _wait(WAIT_AFTER)
	var data := {"callsign": callsign, "tx": String(st.get("tx", "")), "radio_route": radio_route,
		"with_callsign": with_callsign, "samples": samples, "after": hud.call(&"snapshot")}
	var problems: Array = []
	if radio_route < HUD_SEND - 2:
		problems.append("route RADIO in %d of %d samples" % [radio_route, HUD_SEND])
	if with_callsign == 0:
		problems.append("no HUD line with the channel and our callsign %s for the echoed radio voice" % callsign)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("route %s; the echoed radio voice shows as \"%s\" in %d of %d samples" % [
		String((samples[0] as Dictionary).get("route", "")), line, with_callsign, HUD_SEND], data)


func _check_refused() -> Dictionary:
	var data := {}
	var problems: Array = []
	var tune: Dictionary
	if _mode == "officer":
		var st: Dictionary = await _ensure_police_radio()
		data["state_on_duty"] = st
		if not bool(st.get("on", false)):
			return _fail("no working police radio on duty", data)
		var n := _results.size()
		net.request(CHANNEL, {"op": "tune", "tx": "ems"})
		tune = await _result_after("tune", n, 10.0)
		data["tune_ems"] = tune
		if tune.is_empty():
			problems.append("no answer to tuning TALK to EMS")
		elif bool(tune.get("ok", false)) or String(tune.get("reason", "")) != "not_allowed":
			problems.append("tuning TALK to EMS on a police radio was not refused as not_allowed (%s)" % str(tune))
		net.request("police", {"op": "duty", "on": false})
		var off: Dictionary = await _poll_state(_radio_dropped, 20.0)
		data["state_off_duty"] = off
		if bool(off.get("on", false)) or not _channel_ids(off).is_empty():
			problems.append("off duty the radio still works or has channels")
	else:
		var n2 := _results.size()
		net.request(CHANNEL, {"op": "tune", "tx": "pd_dispatch", "hear": ["pd_dispatch"]})
		tune = await _result_after("tune", n2, 10.0)
		data["tune"] = tune
		if tune.is_empty():
			problems.append("no answer to tuning without a radio")
		elif bool(tune.get("ok", false)):
			problems.append("tuning Dispatch without a radio was accepted")
	var voice: Object = await _voice_ready()
	if voice == null:
		problems.append(_why_voice_not_ready())
	else:
		await _wait(0.8)
		_echoes.clear()
		var sent := 0
		for _i in REFUSED_SEND:
			var seq := _next_seq()
			if bool(voice.call(&"test_send", seq, _pattern(seq), CODEC_TEST, FLAG_RADIO)):
				sent += 1
			await _wait(0.1)
		await _wait(WAIT_AFTER)
		var on_radio := _echoes.filter(func(e: Dictionary) -> bool: return (int(e["route"]) & ROUTE_RADIO) != 0).size()
		data["sent"] = sent
		data["back"] = _echoes.size()
		data["radio_back"] = on_radio
		if sent != REFUSED_SEND:
			problems.append("only %d of %d radio packets could be sent" % [sent, REFUSED_SEND])
		if on_radio > 0:
			problems.append("%d radio packets were relayed on a channel we are not in" % on_radio)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("refused: tuning (%s) and %d radio packets, none relayed on the radio" % [
		String(tune.get("reason", "")), int(data.get("sent", 0))], data)


func _check_stolen_engine() -> Dictionary:
	var n := _engine.size()
	net.request("radio_selftest", {})
	if not await _wait_for(func() -> bool: return _engine.size() > n, 10.0):
		return _fail("no radio_selftest_result within 10 s (a server without the stolen radio part?)")
	var d: Dictionary = _engine.back()
	var names: Array = []
	var problems: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				problems.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not names.has(want):
			problems.append("the server ran no %s check" % want)
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


func _check_missing_page() -> Dictionary:
	if _mode != "officer":
		return _skip("needs officer mode (the list is for officers on duty)")
	var view: Object = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if view == null or phone == null or layout == null or not view.has_method(&"_open_radios"):
		return _fail("no Police app view with a Missing radios page, built phone or phone layout")
	var st: Dictionary = await _ensure_police_radio()
	if String(st.get("duty", "")) != "police":
		return _fail("could not go on police duty", {"state": st})
	var was_open := bool(phone.get(&"is_open"))
	UIManager.open(&"phone")
	await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?), so the page can't be looked at")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _wait(0.1)
	layout.call(&"open_app", phone, POLICE_APP)
	await _wait(0.5)
	var out := await _missing_page_open(view, phone)
	view.call(&"go", "home")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return out


func _missing_page_open(view: Object, phone: Object) -> Dictionary:
	var n := _missing.size()
	view.call(&"_open_radios")
	if not await _wait_for(func() -> bool: return _missing.size() > n, 8.0):
		return _fail("no police_radios answer within 8 s", {"police_result": _police.back() if not _police.is_empty() else {}})
	var answer: Dictionary = _missing.back()
	for r: Variant in answer.get("rows", []):
		for key: Variant in (r as Dictionary):
			if not ["serial", "kind", "name", "ago", "cut"].has(String(key)):
				return _fail("the missing list tells more than it should: %s" % key, answer)
	view.call(&"_on_radios", {"rows": [{"serial": NO_SUCH_SERIAL, "kind": "police", "name": "Test Officer", "ago": 120,
		"cut": false}]})
	await _wait(0.2)
	var report := _shown(_button_with(phone as Node, hood.t("Report my radio")), phone)
	if not bool(report["ok"]):
		return _fail("the Report my radio row is not on the screen: %s" % report["why"], {"answer": answer})
	var freq := _button_with(phone as Node, hood.t("New radio frequency"))
	var freq_shown := _shown(freq, phone)
	if not bool(freq_shown["ok"]):
		return _fail("the New radio frequency row is not on the screen: %s" % freq_shown["why"], {"answer": answer})
	var results := _police.size()
	freq.pressed.emit()
	await _wait(0.8)
	if _button_with(phone as Node, hood.t("Sure?")) == null or _police.size() != results:
		return _fail("one tap on New radio frequency did not just ask to confirm", {"results": _police.slice(results)})
	var row := _button_with(phone as Node, hood.t("Kill"))
	var shown := _shown(row, phone)
	var data := {"answer": answer, "shown": shown, "mode": String(view.get(&"_mode"))}
	if not bool(shown["ok"]):
		return _fail("the KILL row is not on the screen: %s" % shown["why"], data)
	var from := _police.size()
	row.pressed.emit()
	var refused := func() -> bool:
		for i in range(from, _police.size()):
			if String((_police[i] as Dictionary).get("reason", "")).contains("missing list"):
				return true
		return false
	if not await _wait_for(refused, 8.0):
		return _fail("KILL on a made up serial got no refusal from the server", data)
	return _pass("Missing radios answers with %d row(s), the KILL row shows at size %s and reaches the server" % [
		(answer.get("rows", []) as Array).size(), str(shown["size"])], data)


func _check_kill_refused() -> Dictionary:
	if not net.feature_on("police"):
		return _skip("the police feature is off on this server")
	var st: Dictionary = await _request_state()
	if String(st.get("duty", "")) == "police":
		net.request("police", {"op": "duty", "on": false})
		st = await _poll_state(func(s: Dictionary) -> bool: return String(s.get("duty", "")) != "police", 20.0)
	var lists := _missing.size()
	var data := {}
	for ask: Dictionary in [{"op": "radios"}, {"op": "radio_kill", "serial": NO_SUCH_SERIAL},
			{"op": "radio_freq"}, {"op": "radio_lost"}]:
		var from := _police.size()
		net.request("police", ask)
		var told := func() -> bool:
			for i in range(from, _police.size()):
				var r: Dictionary = _police[i]
				if not bool(r.get("ok", true)) and String(r.get("reason", "")).contains("on duty"):
					return true
			return false
		if not await _wait_for(told, 8.0):
			return _fail("op %s was not refused off duty" % ask["op"], {"results": _police.slice(from)})
		data[String(ask["op"])] = _police.back()
	if _missing.size() > lists:
		return _fail("the missing list was sent to someone not on police duty", _missing.back())
	if net.feature_on("ems"):
		var n := _ems.size()
		net.request("ems", {"op": "radio_freq"})
		if not await _wait_for(func() -> bool: return _ems.size() > n, 8.0):
			return _fail("no answer to the EMS radio_freq")
		data["ems"] = _ems.back()
		if bool((_ems.back() as Dictionary).get("ok", true)):
			return _fail("someone off EMS duty changed the EMS frequency", data)
	return _pass("off duty: no missing list, no KILL, no new frequency", data)


## Off EMS duty the EMS radio goes back, by clocking off and by leaving the service.
func _check_ems_returned() -> Dictionary:
	if _mode != "officer":
		return _skip("needs officer mode (EMS takes police officers only)")
	if not net.feature_on("ems"):
		return _skip("the ems feature is off on this server")
	var st := await _ems_op({"op": "state"}, "", false)
	if st.is_empty():
		return _fail("no ems_state from the server")
	var joined_here := not bool(st.get("member", false))
	if joined_here:
		st = await _ems_op({"op": "join"}, "member", true)
		if not bool(st.get("member", false)):
			return _skip("EMS does not take us: %s" % String(st.get("join_block", "")), st)
	var out := await _ems_rounds(joined_here)
	if joined_here:
		await _ems_op({"op": "leave"}, "member", false)
	else:
		await _ems_op({"op": "duty", "on": false}, "on_duty", false)
	return out


func _ems_rounds(may_leave: bool) -> Dictionary:
	var data := {}
	var ways := {"clocking off": {"op": "duty", "on": false}}
	if may_leave:
		ways["leaving EMS"] = {"op": "leave"}
	for way: String in ways:
		var st := await _ems_op({"op": "duty", "on": true}, "on_duty", true)
		if not bool(st.get("on_duty", false)):
			var why := String((_ems.back() as Dictionary).get("reason", "")) if not _ems.is_empty() else ""
			if why.contains("bank"):
				return _skip("we are not at the bank: \"%s\"" % why, st)
			return _fail("could not go on EMS duty: \"%s\"" % why, st)
		await _wait(5.5)   # the server issues one radio per 5 s
		net.request(CHANNEL, {"op": "issue"})
		if not await _wait_for(func() -> bool: return _ems_radios() > 0, 10.0):
			return _fail("GET RADIO on EMS duty gave no EMS radio", {"result": _results.back() if not _results.is_empty() else {},
				"radios": _carried_radios()})
		st = await _ems_op(ways[way], "on_duty", false)
		var gone := await _wait_for(func() -> bool: return _ems_radios() == 0, 5.0)
		data[way] = {"state": st, "radios": _carried_radios()}
		if bool(st.get("on_duty", true)):
			return _fail("%s did not end the EMS duty" % way, data)
		if not gone:
			return _fail("an EMS radio is still on us after %s" % way, data)
	return _pass("the EMS radio went back after %s" % " and after ".join(PackedStringArray(ways.keys())), data)


## Sends one EMS request and returns the newest ems_state once its `key` is `want` (or any new one with key ""), else the
## newest after 8 s.
func _ems_op(ask: Dictionary, key: String, want: bool) -> Dictionary:
	var from := _ems_states.size()
	await _wait(0.6)   # the server takes one of each op in a short while
	net.request("ems", ask)
	await _wait_for(func() -> bool: return _ems_states.size() > from and (key == ""
		or bool((_ems_states.back() as Dictionary).get(key, false)) == want), 8.0)
	return _ems_states.back() if not _ems_states.is_empty() else {}


func _ems_radios() -> int:
	return _carried_radios().filter(func(r: Dictionary) -> bool: return String(r["id"]) == EMS_RADIO).size()


## The radio window on made up states (views/radio.gd _on_state); the server's own state is asked for again at the end.
func _check_window_networks() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_radio") if Engine.has_meta(&"hood_rp_radio") else null
	if view == null or UIManager == null:
		return _fail("views/radio.gd is not loaded")
	view.call(&"open_window")
	await _wait(0.8)
	var window: Object = UIManager.find_window(&"hood_rp_radio")
	if window == null or not bool(window.get(&"is_open")):
		return _fail("the radio window did not open")
	var base := {"feature": true, "on": true, "why": "", "duty": "", "kind": "police", "serial": NO_SUCH_SERIAL,
		"stolen": true, "callsign": "Ofc-142", "tx": "pd_dispatch", "tx_block": "", "can_issue": false, "street": false,
		"channels": [{"id": "pd_dispatch", "name": "Police Dispatch", "short": "DISPATCH", "hear": true, "tx": true}],
		"others": [{"serial": NO_SUCH_SERIAL + 1, "kind": "street", "stolen": true}]}
	view.call(&"_on_state", base)
	await _wait(0.3)
	var problems: Array = []
	var data := {}
	for text: String in [hood.t("USE"), hood.t("TALK"), "%s  #%d" % [hood.t("Stolen police radio"), NO_SUCH_SERIAL]]:
		var shown := _shown(_control_with(window as Node, text), window)
		data[text] = shown
		if not bool(shown["ok"]):
			problems.append("%s: %s" % [text, shown["why"]])
	var cut := base.duplicate(true)
	cut.merge({"on": false, "why": "no_signal", "kind": "", "serial": 0, "channels": [], "others": []}, true)
	view.call(&"_on_state", cut)
	await _wait(0.3)
	var silent := _shown(_control_with(window as Node, hood.t("NO SIGNAL")), window)
	data["NO SIGNAL"] = silent
	if not bool(silent["ok"]):
		problems.append("NO SIGNAL: %s" % silent["why"])
	hood.ui.close(&"hood_rp_radio")
	view.call(&"ask_state")
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), data)
	return _pass("the radio window shows a stolen radio's channels, USE for a second one, and NO SIGNAL", data)


## The label or button that says `text`, or null.
func _control_with(root: Node, text: String) -> Control:
	for c: Node in root.find_children("*", "Control", true, false):
		if (c is Label or c is Button) and String(c.get(&"text")) == text and not c.is_queued_for_deletion():
			return c as Control
	return null


## The button that says `text`, or the phone row button with a label that does, or null.
func _button_with(root: Node, text: String) -> Button:
	var n: Node = _control_with(root, text)
	while n != null and n != root:
		if n is Button:
			return n as Button
		n = n.get_parent()
	return null


## Is this control really on the screen: itself and everything above it, up to the window, visible, not faded out and
## with a size, and inside its viewport (as _ring_shown in selftest_interact.gd). {ok, why, size}.
func _shown(c: Control, window: Object) -> Dictionary:
	if c == null:
		return {"ok": false, "why": "there is no such control", "size": Vector2.ZERO}
	var why := ""
	var n: Node = c
	while n != null and why == "":
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			why = "%s is hidden" % n.name
		elif n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			why = "%s has no size" % n.name
		if n == window:
			break
		n = n.get_parent()
	if why == "" and not c.get_viewport().get_visible_rect().intersects(c.get_global_rect()):
		why = "it is off its screen at %s" % str(c.get_global_rect())
	return {"ok": why == "", "why": why, "size": c.size}


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


# ------------------------------------------------------------------ helpers

## On police duty with a working police radio (issued if needed). Returns the last radio state.
func _ensure_police_radio() -> Dictionary:
	var st: Dictionary = await _request_state()
	if String(st.get("duty", "")) != "police":
		net.request("police", {"op": "duty", "on": true})
		st = await _poll_state(_on_police_duty, 20.0)
	if not bool(st.get("on", false)) or String(st.get("kind", "")) != "police":
		net.request(CHANNEL, {"op": "issue"})
		st = await _poll_state(_has_police_radio, 15.0)
	return st


func _on_police_duty(s: Dictionary) -> bool:
	return String(s.get("duty", "")) == "police"


func _has_police_radio(s: Dictionary) -> bool:
	return bool(s.get("on", false)) and String(s.get("kind", "")) == "police"


func _radio_dropped(s: Dictionary) -> bool:
	return not bool(s.get("on", false)) and _channel_ids(s).is_empty()


## Asks for the radio state and returns the answer, or {} after 10 s.
func _request_state() -> Dictionary:
	var n := _states.size()
	net.request(CHANNEL, {"op": "state"})
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() <= end:
		if _states.size() > n:
			return _states[_states.size() - 1]
		await _wait(0.1)
	return {}


## Asks for the state every second until `pred` holds for the newest one or `seconds` pass. Returns the newest state.
func _poll_state(pred: Callable, seconds: float) -> Dictionary:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() <= end:
		if not _states.is_empty() and bool(pred.call(_states[_states.size() - 1])):
			break
		net.request(CHANNEL, {"op": "state"})
		await _wait(1.0)
	return _states[_states.size() - 1] if not _states.is_empty() else {}


## The first radio_result with this op after index `from`, or {} after `seconds`.
func _result_after(op: String, from: int, seconds: float) -> Dictionary:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() <= end:
		for i in range(from, _results.size()):
			var d: Dictionary = _results[i]
			if String(d.get("op", "")) == op:
				return d
		await _wait(0.1)
	return {}


func _channel_ids(st: Dictionary) -> Array:
	var out: Array = []
	var rows: Variant = st.get("channels", [])
	if rows is Array:
		for r: Variant in rows:
			if r is Dictionary:
				out.append(String((r as Dictionary).get("id", "")))
	return out


## Radio rows in the local player's inventory: [{id, uses}].
func _carried_radios() -> Array:
	var out: Array = []
	var me: Node = UIManager.local_player if UIManager != null else null
	var inv: Variant = me.get(&"inventory") if me != null else null
	var slots: Variant = (inv as Object).get(&"slots") if inv is Object else null
	if not slots is Array:
		return out
	for row: Variant in slots:
		if row is Dictionary and str((row as Dictionary).get("id", "")).begins_with("hood_rp_radio"):
			out.append({"id": str((row as Dictionary).get("id", "")), "uses": (row as Dictionary).get("uses", 0)})
	return out


## The voice part once its hello was answered with on; null after 20 s.
func _voice_ready() -> Object:
	var voice := _voice()
	if voice == null:
		return null
	if not _hooked:
		_hooked = true
		voice.connect(&"echo_received", _on_echo)
	var end := Time.get_ticks_msec() + 20000
	while not bool(voice.call(&"is_on")):
		if Time.get_ticks_msec() > end:
			return null
		await _wait(0.25)
	return voice


func _why_voice_not_ready() -> String:
	var voice := _voice()
	if voice == null:
		return "parts/voice.gd is not loaded"
	var ack: Variant = voice.get(&"hello_ack")
	if not ack is Dictionary or (ack as Dictionary).is_empty():
		return "no voice hello answer from the server within 20 s"
	return "the server answered the voice hello with off (%s)" % str((ack as Dictionary).get("why", "?"))


func _voice() -> Object:
	if Engine.has_meta(&"hood_rp_voice"):
		var v: Object = Engine.get_meta(&"hood_rp_voice")
		if v != null and is_instance_valid(v):
			return v
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("voice") if views is Dictionary else null


func _on_echo(speaker: int, seq: int, codec: int, route: int, _payload: PackedByteArray) -> void:
	_echoes.append({"speaker": speaker, "seq": seq, "codec": codec, "route": route})


func _next_seq() -> int:
	var s := _seq
	_seq = (_seq + 1) & 0xFFFF
	return s


## The test pattern: byte i = (seq * 7 + i) & 0xFF.
func _pattern(seq: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(PAYLOAD)
	for i in PAYLOAD:
		out[i] = (seq * 7 + i) & 0xFF
	return out


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
