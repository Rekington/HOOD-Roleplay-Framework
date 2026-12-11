extends Node
## Tester checks for the HOOD RP police and EMS radio (views/radio.gd, parts/voice.gd, server modules/radio.gd and
## modules/voice.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/voice_radio_admin.md part B 7.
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
##                           listener with route RADIO (at least 17), and the server's "who is talking" notice names
##                           our peer with a callsign. Normal mode: skipped (no channel to talk on).
##   radio_hud_callsign      officer mode: while 10 radio test packets go out, the voice HUD (views/voice_hud.gd)
##                           shows our route as RADIO + the channel, and the echoed radio voice as a line with the
##                           channel and our callsign ("Dispatch: Lt-239"). Normal mode: skipped.
##   radio_tx_refused        talking on a channel you are not in is refused: officer mode: tuning TALK to EMS on a
##                           police radio is refused (not_allowed); then off duty the radio drops every channel and 15
##                           radio packets come back without RADIO. Normal mode: tuning is refused (no_radio) and 15
##                           radio packets come back without RADIO.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns the selftest's own result shape
## {status: "pass" | "fail" | "skip", detail, data}.

const CHECKS := ["radio_channels_by_duty", "radio_echo", "radio_hud_callsign", "radio_tx_refused"]
const HUD_META := &"hood_rp_voice_hud"
const HUD_SEND := 10
const SELFTEST_ARG := "--hood-rp-selftest="
const MODE_ARG := "--hood-rp-selftest-mode="
const CHANNEL := "radio"
const POLICE_CHANNELS := ["pd_dispatch", "pd_tac1", "pd_tac2", "joint"]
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
	var radio_back := 0
	for e: Dictionary in _echoes:
		var route := int(e["route"])
		if (route & ROUTE_RADIO) != 0 and (route & ROUTE_ECHO_TEST) != 0 and int(e["speaker"]) == me:
			radio_back += 1
	var talk := {}
	for i in range(talks_from, _talks.size()):
		var t: Dictionary = _talks[i]
		if int(t.get("peer", 0)) == me and bool(t.get("on", false)):
			talk = t
			break
	var data := {"sent": sent, "back": _echoes.size(), "radio_back": radio_back, "talk": talk, "state": st,
		"routes": _echoes.map(func(e: Dictionary) -> int: return int(e["route"])).slice(0, 5)}
	var problems: Array = []
	if sent != ECHO_SEND:
		problems.append("only %d of %d radio packets could be sent" % [sent, ECHO_SEND])
	if radio_back < ECHO_NEED:
		problems.append("only %d of %d came back with route RADIO (need %d; voice_test.json needs \"radio\": \"test\")" % [
			radio_back, ECHO_SEND, ECHO_NEED])
	if talk.is_empty():
		problems.append("no radio_talk notice with our peer")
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
