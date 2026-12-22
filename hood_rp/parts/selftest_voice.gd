extends Node
## Tester checks for HOOD RP voice (parts/voice.gd, server modules/voice.gd), run by parts/selftest.gd. MIT, by
## Rekington. Design: docs/research/voice_radio_admin.md, part A 5 (echo mode).
##
## Inert for players: it only answers run_check(), which the selftest calls when the game was started with
## --hood-rp-selftest. The tester's server must hold rp_admin/voice_test.json for the tester's account, with 10 and 60
## in its offsets ({"account": "test:hood-rp-tester", "offset_m": 10, "offsets_m": [10, 60]}).
##
## Checks (CHECKS, in this order):
##   voice_hud_idle   the voice HUD (views/voice_hud.gd) shows nothing while nobody talks: no talking light, no
##                    lines, no head icons.
##   voice_engine     the server's own checks on a second relay (modules/voice.gd run_selftest, ENGINE_CHECKS): radio and
##                    call audio carries a speaker id that names nobody, a new one per transmission and call; packet
##                    sizes; a flood mutes.
##   voice_node_rpcs  /root/HoodRPVoice has exactly the RPC methods _h (authority) and _v (any_peer), both unreliable.
##   voice_echo_near  virtual listener at 10 m: 30 test packets (codec 255, 300 B, 10 a second) sent, at least 27
##                    echoed back, in order, bytes intact, speaker = our peer id, route PROX + ECHO_TEST.
##   voice_echo_far   virtual listener at 60 m: 30 sent, nothing back (culling by distance).
##   voice_hud_talking virtual listener at 10 m: while 10 test packets go out, the "you are talking" light is on with
##                    route NEAR, and the echoes (our own voice as the listener hears it) put a name line on the
##                    HUD; 1.5 s after the last packet the HUD is empty again.
##   voice_caps       one 2000 B packet, one without voice in it and 40 packets at once: the server's size and rate drop counters rise, and
##                    the next HOOD RP request (the stats request, on the mod channel) still answers.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns the selftest's own result shape
## {status: "pass" | "fail" | "skip", detail, data}.

const ENGINE_CHECKS := ["radio_hides_the_carrier", "radio_new_id_per_talk", "call_hides_the_caller", "packet_size",
	"flood_mutes", "leaving_forgets"]
const CHECKS := ["voice_hud_idle", "voice_engine", "voice_node_rpcs", "voice_echo_near", "voice_echo_far", "voice_hud_talking",
	"voice_caps"]
const HUD_META := &"hood_rp_voice_hud"
const HUD_SEND := 10
const HUD_NEED := 8
const NODE_PATH := ^"/root/HoodRPVoice"
const CHANNEL := "voice"
const CODEC_TEST := 255
const ROUTE_PROX := 1
const ROUTE_ECHO_TEST := 8
const SEND := 30
const NEED_BACK := 27
const PAYLOAD := 300
const NEAR_M := 10.0
const FAR_M := 60.0
const OVERSIZE := 2000
const FLOOD := 40
const WAIT_AFTER := 1.5

var hood
var net: Node
var _echoes: Array = []      # [{speaker, seq, codec, route, payload}]
var _controls: Array = []    # every control answer from the server, in order
var _hooked := false
var _seq := 40000            # test packets use their own seq range


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"voice_engine":
			return await _check_engine()
		"voice_node_rpcs":
			return _check_node_rpcs()
		"voice_echo_near":
			return await _check_echo(NEAR_M, true)
		"voice_echo_far":
			return await _check_echo(FAR_M, false)
		"voice_caps":
			return await _check_caps()
		"voice_hud_idle":
			return _check_hud_idle()
		"voice_hud_talking":
			return await _check_hud_talking()
	return _fail("no voice check named " + check)


# ------------------------------------------------------------------ checks

func _check_engine() -> Dictionary:
	if await _voice_ready() == null:
		return _fail(_why_not_ready())
	var n := _controls.size()
	net.request(CHANNEL, {"op": "selftest"})
	var d: Dictionary = await _answer("selftest", n, 10.0)
	if d.is_empty():
		return _fail("no answer to the voice selftest within 10 s")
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


func _check_node_rpcs() -> Dictionary:
	var node := get_node_or_null(NODE_PATH)
	if node == null:
		return _fail("no node at /root/HoodRPVoice")
	var config := {}
	var script := node.get_script() as Script
	while script != null:
		var c: Variant = script.get_rpc_config()
		if c is Dictionary:
			for method: Variant in c:
				if not config.has(String(method)):
					config[String(method)] = (c as Dictionary)[method]
		script = script.get_base_script()
	if node.has_method(&"get_node_rpc_config"):
		var extra: Variant = node.call(&"get_node_rpc_config")
		if extra is Dictionary:
			for method: Variant in extra:
				config[String(method)] = (extra as Dictionary)[method]
	var names: Array = config.keys()
	names.sort()
	var data := {"methods": names, "config": str(config)}
	if names != ["_h", "_v"]:
		return _fail("RPC methods are %s, expected exactly _h and _v" % ", ".join(PackedStringArray(names)), data)
	var problems: Array = []
	var h: Dictionary = config["_h"]
	var v: Dictionary = config["_v"]
	if int(h.get("rpc_mode", -1)) != MultiplayerAPI.RPC_MODE_AUTHORITY:
		problems.append("_h is not authority")
	if int(v.get("rpc_mode", -1)) != MultiplayerAPI.RPC_MODE_ANY_PEER:
		problems.append("_v is not any_peer")
	for row: Array in [["_h", h], ["_v", v]]:
		var cfg: Dictionary = row[1]
		if int(cfg.get("transfer_mode", -1)) != MultiplayerPeer.TRANSFER_MODE_UNRELIABLE:
			problems.append("%s is not unreliable" % row[0])
		if bool(cfg.get("call_local", false)):
			problems.append("%s is call_local" % row[0])
		if int(cfg.get("channel", 0)) != 0:
			problems.append("%s is not on channel 0" % row[0])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("/root/HoodRPVoice has exactly _h (authority) and _v (any_peer), unreliable, channel 0", data)


## Moves the server's virtual listener to `offset`, sends SEND test packets at 10 a second and compares what comes back.
func _check_echo(offset: float, expect_back: bool) -> Dictionary:
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail(_why_not_ready())
	var moved: Dictionary = await _set_offset(offset)
	if not bool(moved.get("ok", false)):
		return _fail("the server did not move the virtual listener to %s m: %s (needs rp_admin/voice_test.json with this "
			% [offset, moved.get("reason", "no answer")] + "account and this offset)", {"answer": moved,
			"hello": voice.get(&"hello_ack")})
	await _wait(0.3)
	_echoes.clear()
	var first := _seq
	var sent := 0
	for _i in SEND:
		var seq := _next_seq()
		if voice.call(&"test_send", seq, _pattern(seq, PAYLOAD)):
			sent += 1
		await _wait(0.1)
	await _wait(WAIT_AFTER)
	var back := _echoes.duplicate()
	var me := multiplayer.get_unique_id()
	var data := {"offset_m": offset, "sent": sent, "back": back.size(), "first_seq": first, "peer": me,
		"routes": back.map(func(e: Dictionary) -> int: return int(e["route"])).slice(0, 5)}
	if sent != SEND:
		return _fail("only %d of %d test packets could be sent" % [sent, SEND], data)
	if not expect_back:
		if back.is_empty():
			return _pass("nothing came back from a listener %s m away (culled)" % offset, data)
		return _fail("%d packets came back from a listener %s m away" % [back.size(), offset], data)
	var problems: Array = []
	if back.size() < NEED_BACK:
		problems.append("only %d of %d came back (need %d)" % [back.size(), SEND, NEED_BACK])
	var last := -1
	var out_of_order := 0
	var broken := 0
	var wrong := 0
	for e: Dictionary in back:
		var seq := int(e["seq"])
		var offset_in_run := (seq - first) & 0xFFFF
		if offset_in_run >= SEND:
			wrong += 1
			continue
		if offset_in_run <= last:
			out_of_order += 1
		last = offset_in_run
		if e["payload"] != _pattern(seq, PAYLOAD):
			broken += 1
		if int(e["speaker"]) != me or int(e["codec"]) != CODEC_TEST:
			wrong += 1
		var route := int(e["route"])
		if (route & ROUTE_PROX) == 0 or (route & ROUTE_ECHO_TEST) == 0:
			wrong += 1
	data["out_of_order"] = out_of_order
	data["broken"] = broken
	data["wrong_header"] = wrong
	if out_of_order > 0:
		problems.append("%d out of order" % out_of_order)
	if broken > 0:
		problems.append("%d with changed bytes" % broken)
	if wrong > 0:
		problems.append("%d with a wrong speaker, codec, seq or route (PROX and ECHO_TEST expected)" % wrong)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%d of %d came back in order and intact, route PROX at %s m" % [back.size(), SEND, offset], data)


func _check_hud_idle() -> Dictionary:
	var hud := _hud()
	if hud == null:
		return _fail("views/voice_hud.gd is not loaded")
	var snap: Dictionary = hud.call(&"snapshot")
	var problems := _hud_busy(snap)
	if not problems.is_empty():
		return _fail("the voice HUD shows something while nobody talks: " + "; ".join(problems), snap)
	return _pass("nothing shown while idle (HUD column %s)" % ("on screen" if bool(snap.get("hud", false)) else
		"not on screen here"), snap)


func _check_hud_talking() -> Dictionary:
	var hud := _hud()
	if hud == null:
		return _fail("views/voice_hud.gd is not loaded")
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail(_why_not_ready())
	var moved: Dictionary = await _set_offset(NEAR_M)
	if not bool(moved.get("ok", false)):
		return _fail("the server did not move the virtual listener to %s m (rp_admin/voice_test.json)" % NEAR_M,
			{"answer": moved})
	await _wait(0.3)
	var lit := 0
	var near_route := 0
	var with_lines := 0
	var samples: Array = []
	for _i in HUD_SEND:
		voice.call(&"test_send", _next_seq(), _pattern(0, PAYLOAD))
		await _wait(0.1)
		var snap: Dictionary = hud.call(&"snapshot")
		if bool(snap.get("talking", false)):
			lit += 1
		if String(snap.get("route", "")) == "NEAR":
			near_route += 1
		if not (snap.get("lines", []) as Array).is_empty():
			with_lines += 1
		if samples.size() < 3:
			samples.append(snap)
	await _wait(WAIT_AFTER)
	var after: Dictionary = hud.call(&"snapshot")
	var data := {"sent": HUD_SEND, "lit": lit, "near_route": near_route, "with_lines": with_lines, "samples": samples,
		"after": after}
	var problems: Array = []
	if lit < HUD_NEED:
		problems.append("the talking light was on in %d of %d samples (need %d)" % [lit, HUD_SEND, HUD_NEED])
	if near_route < HUD_NEED:
		problems.append("route NEAR in %d of %d samples" % [near_route, HUD_SEND])
	if with_lines == 0:
		problems.append("no name line for the echoed voice")
	var busy := _hud_busy(after)
	if not busy.is_empty():
		problems.append("%.1f s after the last packet: %s" % [WAIT_AFTER, "; ".join(busy)])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("talking light on in %d of %d samples, route NEAR, a name line for the echo (%s); empty again after"
		% [lit, HUD_SEND, ", ".join(PackedStringArray((samples.back() as Dictionary).get("lines", []) as Array))], data)


## What the voice HUD shows that it should not while nobody talks.
func _hud_busy(snap: Dictionary) -> Array:
	var out: Array = []
	if bool(snap.get("talking", false)):
		out.append("the talking light is on")
	if not (snap.get("lines", []) as Array).is_empty():
		out.append("lines: " + ", ".join(PackedStringArray(snap.get("lines", []) as Array)))
	if int(snap.get("icons", 0)) > 0:
		out.append("%d head icon(s)" % int(snap.get("icons", 0)))
	if bool(snap.get("row_visible", false)):
		out.append("the talking row is drawn")
	if int(snap.get("line_nodes", 0)) > 0:
		out.append("%d line label(s) drawn" % int(snap.get("line_nodes", 0)))
	return out


func _hud() -> Object:
	var o: Object = Engine.get_meta(HUD_META) if Engine.has_meta(HUD_META) else null
	return o if o != null and is_instance_valid(o) and o.has_method(&"snapshot") else null


func _check_caps() -> Dictionary:
	var voice: Object = await _voice_ready()
	if voice == null:
		return _fail(_why_not_ready())
	var before: Dictionary = await _stats()
	if before.is_empty():
		return _fail("the server did not answer the voice stats request")
	voice.call(&"test_send", _next_seq(), _pattern(0, OVERSIZE))
	voice.call(&"test_send", _next_seq(), PackedByteArray())
	for i in FLOOD:
		voice.call(&"test_send", _next_seq(), _pattern(i, PAYLOAD))
	await _wait(1.0)
	var after: Dictionary = await _stats()
	var data := {"before": before, "after": after}
	if after.is_empty():
		return _fail("after the flood the next HOOD RP request (voice stats) got no answer", data)
	var b: Dictionary = before.get("drops", {})
	var a: Dictionary = after.get("drops", {})
	var size_up := int(a.get("size", 0)) - int(b.get("size", 0))
	var rate_up := int(a.get("rate", 0)) - int(b.get("rate", 0))
	data["size_dropped"] = size_up
	data["rate_dropped"] = rate_up
	var problems: Array = []
	if size_up < 2:
		problems.append("the %d B packet and the empty one were not both dropped for size (%d)" % [OVERSIZE, size_up])
	if rate_up < 1:
		problems.append("%d packets at once were not dropped for rate" % FLOOD)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("dropped %d for size and %d for rate; the next request still answered" % [size_up, rate_up], data)


# ------------------------------------------------------------------ helpers

## The voice part once its hello was answered with on; null after 20 s.
func _voice_ready() -> Object:
	var voice := _voice()
	if voice == null:
		return null
	if not _hooked:
		_hooked = true
		voice.connect(&"echo_received", _on_echo)
		voice.connect(&"control_received", func(d: Dictionary) -> void: _controls.append(d))
	var end := Time.get_ticks_msec() + 20000
	while not bool(voice.call(&"is_on")):
		if Time.get_ticks_msec() > end:
			return null
		await _wait(0.25)
	return voice


func _why_not_ready() -> String:
	var voice := _voice()
	if voice == null:
		return "parts/voice.gd is not loaded"
	var ack: Dictionary = voice.get(&"hello_ack")
	if ack.is_empty():
		return "no voice hello answer from the server within 20 s (feature voice %s)" % (
			"on" if net.feature_on("voice") else "off")
	return "the server answered the voice hello with off (%s)" % String(ack.get("why", "?"))


func _voice() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("voice") if views is Dictionary else null


func _on_echo(speaker: int, seq: int, codec: int, route: int, payload: PackedByteArray) -> void:
	_echoes.append({"speaker": speaker, "seq": seq, "codec": codec, "route": route, "payload": payload})


func _set_offset(offset: float) -> Dictionary:
	var n := _controls.size()
	net.request(CHANNEL, {"op": "test", "offset_m": offset})
	return await _answer("test", n, 10.0)


func _stats() -> Dictionary:
	var n := _controls.size()
	net.request(CHANNEL, {"op": "stats"})
	return await _answer("stats", n, 10.0)


## The first control answer with this op after index `from`, or {} after `seconds`.
func _answer(op: String, from: int, seconds: float) -> Dictionary:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() <= end:
		for i in range(from, _controls.size()):
			var d: Dictionary = _controls[i]
			if String(d.get("op", "")) == op:
				return d
		await _wait(0.1)
	return {}


func _next_seq() -> int:
	var s := _seq
	_seq = (_seq + 1) & 0xFFFF
	return s


## The test pattern: byte i = (seq * 7 + i) & 0xFF.
func _pattern(seq: int, size: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size)
	for i in size:
		out[i] = (seq * 7 + i) & 0xFF
	return out


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}
