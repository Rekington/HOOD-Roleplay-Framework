extends Node
## HOOD RP voice, client side (Phase 2: transport and proximity voice; server feature `voice`). MIT, by Rekington.
## Design: docs/research/voice_radio_admin.md, part A. The server (hood_rp_server modules/voice.gd) decides who hears
## whom; this file only captures, sends, receives and plays.
##
## Transport: our own node /root/HoodRPVoice with exactly two RPC methods, frozen, the same as the server's:
##   _v(p) any_peer, unreliable: client -> server. p = seq u16 | codec u8 | flags u8 | payload. Never runs here.
##   _h(p) authority, unreliable: server -> client, and only from peer 1. p = speaker i32 | seq u16 | codec u8 |
##         route u8 | payload. Route bits 1 PROX, 2 RADIO, 4 CALL, 8 ECHO_TEST. speaker is a peer id only with PROX;
##         radio and call audio alone carries a negative alias that names nobody (a new one per transmission and call).
## Control on the HOOD RP mod channel `voice` through net.gd: hello {v, enc, dec} once RP is on and the feature is
## on; audio is sent only after the server's hello answer says on (part A 2.4).
##
## Talking: push to talk on the InputMap action `hood_rp_voice_ptt` when it exists (the keys store makes it), else the
## physical V key. Radio push to talk (Phase 3) on `hood_rp_radio_ptt`, else the physical Caps Lock key: it talks only
## while views/radio.gd says the server gave us a talk channel (radio_can_talk), and those packets carry flags bit 0
## (FLAG_RADIO): the server then relays them on our talk channel as well as nearby. Never while a text field has
## focus, the phone is typing, the game window is unfocused, or the local player is dead.
## Per speaker radio volume: views/radio.gd puts a dB value per talker alias in radio_gain_db (from the channel they talk
## on), and the newest one under 0 for a talker who also stands near; the flat radio player of that speaker plays at it.
## For other parts: Engine.get_meta(&"hood_rp_voice") is this node.
## Capture and codec: Steam voice (parts/voice_steam.gd). Without Steam voice: listen only, one log line. The Godot
## microphone + ADPCM fallback (part A 1.2) is a stub behind ADPCM_FALLBACK, off.
## Steam sends nothing during silence; we gather what it gives and send every SEND_EVERY s, at most SELF_CAP packets a
## second (the server allows 15), and keep reading TAIL_SECONDS after the key is released.
##
## Playback: per speaker one AudioStreamPlayer3D under their CameraPivot/Head/Mouth (then Head, then the body) on bus
## HoodRPVoice for PROX, and one flat AudioStreamPlayer (bus HoodRPRadio or HoodRPPhone) for RADIO or CALL, both fed
## from one decode through a small jitter buffer (start after START_PACKETS packets or START_WAIT_MS, reorder by seq,
## drop late and duplicate packets, catch up past MAX_QUEUED_MS). A listener both near and on the radio or call hears
## the flat copy only beyond FLAT_ALSO_BEYOND metres. Players are made on the first packet and freed after
## SPEAKER_IDLE_MS of silence. The buses are made at run time and made again if the game reloads its bus layout.
##
## Test mode (game started with --hood-rp-selftest=..., the headless tester): codec 255 is also offered, and
## test_send() sends a raw packet past every client cap. Echoed packets (route ECHO_TEST) are never played: they come
## out of echo_received for parts/selftest_voice.gd.
##
## On screen (views/voice_hud.gd reads these, nothing here draws): sending() says whether our mic is going out now
## and on which route, mic_level() is our own input level (Steam's compressed voice decoded here at LEVEL_RATE only to
## measure it; never played), heard() lists who we heard in the last HEARD_KEEP_MS and on which routes, with their
## level. set_mic_test(true) records and measures without sending anything (the mic test in F5 > CONTROLS). Echoed
## test packets count as heard (under our own id), so the tester sees the HUD react; they are still never played.
##
## Game parts used: Net (is_online, is_server, steam_available), NetUtil.player_for_peer (core/net_util.gd), the
## player body's CameraPivot/Head/Mouth (player/player.gd), UIManager.local_player, AudioServer. No game patch.

signal echo_received(speaker: int, seq: int, codec: int, route: int, payload: PackedByteArray)
signal control_received(data: Dictionary)

const MOD := "hood_rp"
const CHANNEL := "voice"
const FEATURE := "voice"
const PROTOCOL_V := 1
const NODE_NAME := "HoodRPVoice"

const CODEC_STEAM := 1
const CODEC_ADPCM := 2
const CODEC_TEST := 255
const ROUTE_PROX := 1
const ROUTE_RADIO := 2
const ROUTE_CALL := 4
const ROUTE_ECHO_TEST := 8
const FLAG_RADIO := 1
const HEAD_OUT := 4        # seq u16, codec u8, flags u8
const HEAD_IN := 8         # speaker i32, seq u16, codec u8, route u8
const MAX_PAYLOAD := 1200

const PTT_ACTION := &"hood_rp_voice_ptt"
const PTT_KEY := KEY_V
const RADIO_PTT_ACTION := &"hood_rp_radio_ptt"
const RADIO_PTT_KEY := KEY_CAPSLOCK
const SEND_EVERY := 0.1
const FLUSH_AT := 900      # bytes gathered: send at once, before SEND_EVERY
const TAIL_SECONDS := 0.4
const SELF_CAP := 12       # packets per second, our own hard cap
const ADPCM_FALLBACK := false   # part A 1.2: Godot microphone + 12 kHz ADPCM; not built yet, stays off

const DECODE_RATE := 24000
const BUFFER_SECONDS := 0.5
const FRAME_MS := 100
const START_PACKETS := 2
const START_WAIT_MS := 150
const MAX_QUEUED_MS := 400
const DRAINED_FRAMES := 1200    # 50 ms at DECODE_RATE: below this a gap is skipped
const PUSH_LIMIT := 6000        # 250 ms at DECODE_RATE: most frames handed to a player at once
const SPEAKER_IDLE_MS := 10000
const MAX_DISTANCE := 40.0
const UNIT_SIZE := 6.0
const FLAT_ALSO_BEYOND := 10.0

const LEVEL_RATE := 11025      # Hz our own voice is decoded at, only to measure the mic level
const LEVEL_FALL := 1.6         # mic level fall per second (the bar drops smoothly)
const SENDING_MS := 350         # a packet sent this recently: the "you are talking" light stays on
const HEARD_KEEP_MS := 2500     # heard() forgets a speaker after this long

const BUS_VOICE := &"HoodRPVoice"
const BUS_RADIO := &"HoodRPRadio"
const BUS_PHONE := &"HoodRPPhone"

const HELLO_RETRY := 3.0
const HELLO_TRIES := 5
const SELFTEST_ARG := "--hood-rp-selftest="
const STEAM_FILE := "voice_steam.gd"

var hood
var net: Node
var selftest := false
var hello_ack := {}          # the server's hello answer
var stats := {"sent": 0, "sent_bytes": 0, "self_capped": 0, "recv": 0, "recv_bytes": 0, "bad": 0, "late": 0,
	"echo": 0}
## Set by views/radio.gd: the server gave us a radio talk channel and nothing blocks talking on it.
var radio_can_talk := false
## Set by views/radio.gd: talker alias (0: the newest) -> dB of their flat radio player (the channel's volume).
var radio_gain_db := {}

var _node: Node
var _steam: Node             # parts/voice_steam.gd, or null
var _enc: Array = []
var _dec: Array = []
var _on := false             # the server said on: we may send
var _hello_sent := false
var _hello_tries := 0
var _hello_wait := 0.0
var _talking := false
var _tail := 0.0
var _gather := PackedByteArray()
var _send_wait := 0.0
var _seq := 0
var _flags := 0              # flags of what is being gathered now (FLAG_RADIO while the radio key talks)
var _sent_ms: Array[int] = []
var _speakers := {}          # peer -> Speaker
var _blocked := {}           # peer -> true
var _sweep := 0.0
var _bus_check_queued := false
var _listen_only_said := false
var _sent_at_ms := -100000    # last packet that went out (talking or the tester's test_send)
var _sent_flags := 0
var _level := 0.0            # our own mic level, 0..1 (peak), falls by LEVEL_FALL a second
var _mic_test := false       # recording only to show the level; nothing is sent
var _heard := {}             # peer -> {at, routes: {route bit: ms}, level}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			selftest = true
	Engine.set_meta(&"hood_rp_voice", self)
	var root := get_tree().root
	if root.get_node_or_null(NodePath(NODE_NAME)) != null:
		hood.log_info("voice: /root/%s already exists; voice stays off" % NODE_NAME, MOD)
		set_process(false)
		return
	var node := VoiceNode.new()
	node.name = NODE_NAME
	node.owner_part = self
	_node = node
	root.add_child.call_deferred(_node)
	_ensure_buses()
	if AudioServer.has_signal(&"bus_layout_changed"):
		AudioServer.bus_layout_changed.connect(_queue_bus_check)
	net.on(CHANNEL, _on_control)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_maybe_hello())


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_voice") and Engine.get_meta(&"hood_rp_voice") == self:
		Engine.remove_meta(&"hood_rp_voice")
	_stop_capture()
	if is_instance_valid(_node):
		_node.queue_free()


# ------------------------------------------------------------------ for the selftest and later screens

## The server said on: audio may go out.
func is_on() -> bool:
	return _on


## Don't hear this player (session only). The server is told, so it stops sending them too.
func set_blocked(peer: int, blocked: bool) -> void:
	if blocked:
		_blocked[peer] = true
		_free_speaker(peer)
	else:
		_blocked.erase(peer)
	net.request(CHANNEL, {"op": "block", "peer": peer, "on": blocked})


## Test mode only: one raw packet with this seq, codec, flags and payload, past the client caps and push to talk.
func test_send(seq: int, payload: PackedByteArray, codec := CODEC_TEST, flags := 0) -> bool:
	if not selftest:
		return false
	return _send_packet(seq & 0xFFFF, codec, flags & 0xFF, payload)


## The radio push to talk key is held and talking is allowed now (for views/radio.gd's squelch clicks).
func radio_key_held() -> bool:
	return _keys_allowed() and _radio_key()


## Our mic is going out now: {on, radio, held}. on: the talk key is held and allowed, or a packet went out in the last
## SENDING_MS (the tail, and the tester's test_send). radio: what goes out carries the radio flag. held: a talk key
## is held right now (lit even while Steam has nothing to send in a silence).
func sending() -> Dictionary:
	var recent := Time.get_ticks_msec() - _sent_at_ms < SENDING_MS
	var radio := ((_flags if _talking else _sent_flags) & FLAG_RADIO) != 0
	return {"on": _talking or recent, "radio": radio, "held": _talking}


## Our own mic input level, 0..1 (peak of what Steam captured), while we talk or the mic test runs; 0 otherwise.
func mic_level() -> float:
	return _level


## Who we heard lately: speaker (a peer, or a negative alias) -> {at (ms), routes: {ROUTE_* bit: last ms}, level 0..1}.
## Includes echoed test packets.
func heard() -> Dictionary:
	return _heard


## Steam voice can record here (the mic test and talking need it).
func can_record() -> bool:
	_ensure_steam()
	return _steam != null and bool(_steam.call(&"available"))


## The mic test: record and measure only, send nothing. False when Steam voice can't record here.
func set_mic_test(on: bool) -> bool:
	if on and not can_record():
		_mic_test = false
		return false
	_mic_test = on
	if not on and not _talking and _tail <= 0.0:
		_stop_capture()
	return true


func mic_test_on() -> bool:
	return _mic_test


## The radio key as the KEYS window names it.
func radio_key_name() -> String:
	return "action %s" % RADIO_PTT_ACTION if InputMap.has_action(RADIO_PTT_ACTION) else "Caps Lock"


# ------------------------------------------------------------------ hello and control

func _on_active_changed(on: bool) -> void:
	if on:
		_maybe_hello()
	else:
		_reset_session()


func _maybe_hello() -> void:
	if _hello_sent or not net.active or not net.feature_on(FEATURE) or _node == null:
		return
	_choose_codecs()
	_hello_sent = true
	_hello_tries = 1
	_hello_wait = HELLO_RETRY
	net.request(CHANNEL, {"op": "hello", "v": PROTOCOL_V, "enc": _enc, "dec": _dec})


func _choose_codecs() -> void:
	_enc = []
	_dec = []
	_ensure_steam()
	if _steam != null and bool(_steam.call(&"available")):
		_enc.append(CODEC_STEAM)
		_dec.append(CODEC_STEAM)
	if ADPCM_FALLBACK:
		pass   # part A 1.2 (Godot mic + ADPCM): not built; it would add CODEC_ADPCM to _enc and _dec here
	if selftest:
		_enc.append(CODEC_TEST)
		_dec.append(CODEC_TEST)
	if not _enc.has(CODEC_STEAM) and not _listen_only_said:
		_listen_only_said = true
		hood.log_info("voice: Steam voice is not available here: listen only (you can't talk, and you hear only voices "
			+ "this game can decode)", MOD)


func _ensure_steam() -> void:
	if _steam != null:
		return
	var path: String = (get_script() as Script).resource_path.get_base_dir().path_join(STEAM_FILE)
	var script: Variant = load(path) if FileAccess.file_exists(path) else null
	if script is Script:
		_steam = (script as Script).new()
		_steam.name = "SteamVoice"
		add_child(_steam)


func _on_control(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d := data as Dictionary
	if String(d.get("op", "")) == "hello":
		_hello_wait = 0.0
		var on := bool(d.get("on", false)) and int(d.get("v", 0)) == PROTOCOL_V
		if not on and String(d.get("why", "")) == "not_ready" and _hello_tries < HELLO_TRIES:
			_hello_wait = HELLO_RETRY   # identity has not verified us yet: ask again
			return
		hello_ack = d
		_on = on
		if on:
			hood.log_info("voice on: range %s m, push to talk %s" % [d.get("range", "?"), _ptt_name()], MOD)
		else:
			hood.log_info("voice off on this server (%s)" % String(d.get("why", "?")), MOD)
	control_received.emit(d)


func _ptt_name() -> String:
	return "action %s" % PTT_ACTION if InputMap.has_action(PTT_ACTION) else "V"


func _reset_session() -> void:
	_stop_capture()
	_on = false
	_hello_sent = false
	_hello_tries = 0
	_hello_wait = 0.0
	hello_ack = {}
	radio_can_talk = false
	radio_gain_db.clear()
	_blocked.clear()
	_heard.clear()
	_mic_test = false
	for peer: int in _speakers.keys():
		_free_speaker(peer)


# ------------------------------------------------------------------ talking

func _process(delta: float) -> void:
	if _hello_wait > 0.0:
		_hello_wait -= delta
		if _hello_wait <= 0.0 and _hello_sent and not _on and _hello_tries < HELLO_TRIES and net.active:
			_hello_tries += 1
			_hello_wait = HELLO_RETRY
			net.request(CHANNEL, {"op": "hello", "v": PROTOCOL_V, "enc": _enc, "dec": _dec})
	_level = maxf(0.0, _level - LEVEL_FALL * delta)
	_capture(delta)
	_pump_all()
	_sweep += delta
	if _sweep >= 1.0:
		_sweep = 0.0
		_free_idle()
		_forget_heard()


func _capture(delta: float) -> void:
	var can := _on and _enc.has(CODEC_STEAM) and _steam != null
	var keys_ok := can and _keys_allowed()
	var radio := keys_ok and radio_can_talk and _radio_key()
	var want := radio or (keys_ok and _voice_key())
	var flags := FLAG_RADIO if radio else 0
	if want and (_talking or _tail > 0.0) and flags != _flags:
		_flush()   # gathered under the other key: it goes out with the old flags
	if want:
		_flags = flags
	if want and not _talking:
		_talking = true
		_tail = 0.0
		_send_wait = SEND_EVERY
		_steam.call(&"start")
	elif not want and _talking:
		_talking = false
		_tail = TAIL_SECONDS if can else 0.0
		if not can:
			_stop_capture()
			return
	if not _talking and _tail <= 0.0:
		_test_capture()
		return
	var got: PackedByteArray = _steam.call(&"read")
	_measure(got)
	_gather.append_array(got)
	_send_wait -= delta
	if _send_wait <= 0.0 or _gather.size() >= FLUSH_AT:
		_send_wait = SEND_EVERY
		_flush()
	if not _talking:
		_tail -= delta
		if _tail <= 0.0:
			_flush()
			_stop_capture()


## The mic test while not talking: record, measure, throw away.
func _test_capture() -> void:
	if not _mic_test:
		return
	if _steam == null or not is_instance_valid(_steam):
		_mic_test = false
		return
	if not bool(_steam.get(&"recording")):
		_steam.call(&"start")
	_measure(_steam.call(&"read"))


## Our own level from what Steam captured: decoded at LEVEL_RATE, peak taken, never played.
func _measure(data: PackedByteArray) -> void:
	if data.is_empty() or _steam == null:
		return
	var frames: PackedVector2Array = _steam.call(&"decode", data, LEVEL_RATE)
	_level = maxf(_level, _peak(frames))


func _peak(frames: PackedVector2Array) -> float:
	var most := 0.0
	var i := 0
	var n := frames.size()
	while i < n:
		most = maxf(most, absf(frames[i].x))
		i += 3
	return minf(most, 1.0)


func _stop_capture() -> void:
	_talking = false
	_tail = 0.0
	_gather = PackedByteArray()
	if _steam != null and is_instance_valid(_steam):
		_steam.call(&"stop")


func _flush() -> void:
	while not _gather.is_empty():
		var n := mini(_gather.size(), MAX_PAYLOAD)
		var chunk := _gather.slice(0, n)
		_gather = _gather.slice(n)
		if not _self_cap_ok():
			stats["self_capped"] = int(stats["self_capped"]) + 1
			continue
		if _send_packet(_seq, CODEC_STEAM, _flags, chunk):
			_seq = (_seq + 1) & 0xFFFF


## Talking keys count now: the game window has focus, no text field or phone typing, and we are not dead.
func _keys_allowed() -> bool:
	var window := get_window()
	if window == null or not window.has_focus():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	var keys: Object = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	if keys != null and keys.has_method(&"typing") and bool(keys.call(&"typing")):
		return false
	var me: Node = UIManager.local_player if UIManager != null else null
	if me == null or (me.has_method(&"is_dead") and bool(me.call(&"is_dead")) and not
			(me.has_method(&"is_downed") and bool(me.call(&"is_downed")))):
		return false   # dead: no voice (downed may whisper; the server decides)
	return true


## Proximity push to talk is on: held, or toggled on (parts/binds.gd active: V or Mouse 4, HOLD or TOGGLE).
func _voice_key() -> bool:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds != null and is_instance_valid(binds) and binds.has_method(&"active") and InputMap.has_action(PTT_ACTION):
		return bool(binds.call(&"active", "voice_ptt"))
	if InputMap.has_action(PTT_ACTION):
		return Input.is_action_pressed(PTT_ACTION)
	return Input.is_physical_key_pressed(PTT_KEY)


## Radio push to talk is on: held, or toggled on (Caps Lock or Mouse 5).
func _radio_key() -> bool:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds != null and is_instance_valid(binds) and binds.has_method(&"active") and InputMap.has_action(RADIO_PTT_ACTION):
		return bool(binds.call(&"active", "radio_ptt"))
	if InputMap.has_action(RADIO_PTT_ACTION):
		return Input.is_action_pressed(RADIO_PTT_ACTION)
	return Input.is_physical_key_pressed(RADIO_PTT_KEY)


func _self_cap_ok() -> bool:
	var now := Time.get_ticks_msec()
	while not _sent_ms.is_empty() and now - _sent_ms[0] >= 1000:
		_sent_ms.pop_front()
	if _sent_ms.size() >= SELF_CAP:
		return false
	_sent_ms.append(now)
	return true


func _send_packet(seq: int, codec: int, flags: int, payload: PackedByteArray) -> bool:
	if not _on or not is_instance_valid(_node) or not _node.is_inside_tree():
		return false
	if not Net.is_online() or Net.is_server():
		return false
	var p := PackedByteArray()
	p.resize(HEAD_OUT)
	p.encode_u16(0, seq)
	p[2] = codec
	p[3] = flags
	p.append_array(payload)
	_node.rpc_id(1, &"_v", p)
	_sent_at_ms = Time.get_ticks_msec()
	_sent_flags = flags
	stats["sent"] = int(stats["sent"]) + 1
	stats["sent_bytes"] = int(stats["sent_bytes"]) + p.size()
	return true


# ------------------------------------------------------------------ hearing

## From VoiceNode._h, already checked to come from peer 1.
func _on_packet(p: PackedByteArray) -> void:
	if p.size() < HEAD_IN or p.size() > HEAD_IN + MAX_PAYLOAD:
		stats["bad"] = int(stats["bad"]) + 1
		return
	stats["recv"] = int(stats["recv"]) + 1
	stats["recv_bytes"] = int(stats["recv_bytes"]) + p.size()
	var speaker := p.decode_s32(0)
	var seq := p.decode_u16(4)
	var codec := int(p[6])
	var route := int(p[7])
	var payload := p.slice(HEAD_IN)
	if (route & ROUTE_ECHO_TEST) != 0:
		stats["echo"] = int(stats["echo"]) + 1
		_note_heard(multiplayer.get_unique_id(), route, 0.5)
		echo_received.emit(speaker, seq, codec, route, payload)
		return   # never played
	if codec == CODEC_TEST or not _dec.has(codec) or _blocked.has(speaker) or speaker == 0 \
			or (speaker < 0 and (route & ROUTE_PROX) != 0):
		return
	if Net.has_method(&"local_id") and speaker == Net.local_id():
		return
	var frames := PackedVector2Array()
	if codec == CODEC_STEAM and _steam != null:
		frames = _steam.call(&"decode", payload, DECODE_RATE)
	if frames.is_empty():
		stats["bad"] = int(stats["bad"]) + 1
		return
	_note_heard(speaker, route, _peak(frames))
	_queue(_speaker(speaker), seq, route, frames)


func _note_heard(speaker: int, route: int, level: float) -> void:
	var now := Time.get_ticks_msec()
	var h: Dictionary = _heard.get(speaker, {})
	if h.is_empty():
		h = {"at": now, "routes": {}, "level": 0.0}
		_heard[speaker] = h
	h["at"] = now
	h["level"] = level
	var routes: Dictionary = h["routes"]
	for bit: int in [ROUTE_PROX, ROUTE_RADIO, ROUTE_CALL]:
		if (route & bit) != 0:
			routes[bit] = now


func _forget_heard() -> void:
	var now := Time.get_ticks_msec()
	for peer: int in _heard.keys():
		if now - int((_heard[peer] as Dictionary)["at"]) > HEARD_KEEP_MS:
			_heard.erase(peer)


func _speaker(peer: int) -> Speaker:
	var sp: Speaker = _speakers.get(peer)
	if sp == null:
		sp = Speaker.new()
		sp.peer = peer
		_speakers[peer] = sp
	return sp


func _queue(sp: Speaker, seq: int, route: int, frames: PackedVector2Array) -> void:
	var now := Time.get_ticks_msec()
	sp.last_ms = now
	if sp.next_seq < 0:
		sp.next_seq = seq
		sp.first_ms = now
	elif _seq_diff(seq, sp.next_seq) < 0:
		if sp.started:
			stats["late"] = int(stats["late"]) + 1
			return
		sp.next_seq = seq   # still buffering: an earlier packet came second
	if sp.queue.has(seq):
		return
	sp.queue[seq] = [route, frames]
	# more than MAX_QUEUED_MS waiting (queue plus what the players still hold): drop the oldest and catch up
	var held_ms := _buffered(sp) * 1000 / DECODE_RATE
	var guard := 0
	while sp.queue.size() > 1 and sp.queue.size() * FRAME_MS + held_ms > MAX_QUEUED_MS and guard < 64:
		guard += 1
		sp.queue.erase(sp.next_seq)
		sp.next_seq = (sp.next_seq + 1) & 0xFFFF
	if not sp.started and sp.queue.size() >= START_PACKETS:
		sp.started = true


func _pump_all() -> void:
	var now := Time.get_ticks_msec()
	for peer: int in _speakers:
		var sp: Speaker = _speakers[peer]
		if not sp.started:
			if sp.queue.is_empty() or now - sp.first_ms < START_WAIT_MS:
				continue
			sp.started = true
		_pump(sp)


func _pump(sp: Speaker) -> void:
	var guard := 0
	while guard < 16:
		guard += 1
		if sp.queue.has(sp.next_seq):
			var entry: Array = sp.queue[sp.next_seq]
			var route := int(entry[0])
			var frames: PackedVector2Array = entry[1]
			var near := (route & ROUTE_PROX) != 0
			var flat := (route & (ROUTE_RADIO | ROUTE_CALL)) != 0 and (not near or _distance_to(sp.peer) > FLAT_ALSO_BEYOND)
			var pos_pb: AudioStreamGeneratorPlayback = _pos_playback(sp) if near else null
			var flat_pb: AudioStreamGeneratorPlayback = _flat_playback(sp, route) if flat else null
			if (pos_pb != null or flat_pb != null) and _buffered(sp) + frames.size() > PUSH_LIMIT:
				return   # enough is playing; the rest waits in the queue (bounded by MAX_QUEUED_MS)
			if pos_pb != null and pos_pb.get_frames_available() < frames.size():
				return
			if flat_pb != null and flat_pb.get_frames_available() < frames.size():
				return
			if pos_pb != null:
				pos_pb.push_buffer(frames)
			if flat_pb != null:
				flat_pb.push_buffer(frames)
			sp.queue.erase(sp.next_seq)
			sp.next_seq = (sp.next_seq + 1) & 0xFFFF
		elif sp.queue.is_empty():
			if _buffered(sp) < DRAINED_FRAMES:
				sp.started = false   # the talk spurt ended: the next one buffers again
				sp.next_seq = -1
			return
		elif _buffered(sp) < DRAINED_FRAMES:
			sp.next_seq = (sp.next_seq + 1) & 0xFFFF   # a lost packet: its gap plays as silence
		else:
			return


## Frames still queued in the speaker's generators (the larger of the two).
func _buffered(sp: Speaker) -> int:
	var most := 0
	if sp.pos_pb != null and is_instance_valid(sp.pos):
		most = maxi(most, sp.pos_cap - sp.pos_pb.get_frames_available())
	if sp.flat_pb != null and is_instance_valid(sp.flat):
		most = maxi(most, sp.flat_cap - sp.flat_pb.get_frames_available())
	return most


func _pos_playback(sp: Speaker) -> AudioStreamGeneratorPlayback:
	if is_instance_valid(sp.pos) and sp.pos.is_inside_tree() and sp.pos_pb != null:
		return sp.pos_pb
	var mouth := _mouth_of(sp.peer)
	if mouth == null:
		return null   # no body here (not streamed in): nothing to place the voice on
	var player := AudioStreamPlayer3D.new()
	player.name = "HoodRPVoice_%d" % sp.peer
	player.stream = _generator()
	player.bus = BUS_VOICE
	player.max_distance = MAX_DISTANCE
	player.unit_size = UNIT_SIZE
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	mouth.add_child(player)
	player.play()
	sp.pos = player
	sp.pos_pb = player.get_stream_playback() as AudioStreamGeneratorPlayback
	sp.pos_cap = sp.pos_pb.get_frames_available() if sp.pos_pb != null else 0
	return sp.pos_pb


func _flat_playback(sp: Speaker, route: int) -> AudioStreamGeneratorPlayback:
	var bus := BUS_PHONE if (route & ROUTE_CALL) != 0 else BUS_RADIO
	if not is_instance_valid(sp.flat) or sp.flat_pb == null:
		var player := AudioStreamPlayer.new()
		player.name = "HoodRPVoiceFlat_%d" % sp.peer
		player.stream = _generator()
		player.bus = bus
		add_child(player)
		player.play()
		sp.flat = player
		sp.flat_pb = player.get_stream_playback() as AudioStreamGeneratorPlayback
		sp.flat_cap = sp.flat_pb.get_frames_available() if sp.flat_pb != null else 0
	elif sp.flat.bus != bus:
		sp.flat.bus = bus
	var gain: float = float(radio_gain_db.get(sp.peer if sp.peer < 0 else 0, 0.0)) if bus == BUS_RADIO else 0.0
	if not is_equal_approx(sp.flat.volume_db, gain):
		sp.flat.volume_db = gain
	return sp.flat_pb


func _generator() -> AudioStreamGenerator:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = DECODE_RATE
	gen.buffer_length = BUFFER_SECONDS
	return gen


func _mouth_of(peer: int) -> Node3D:
	var body := NetUtil.player_for_peer(peer) as Node3D
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return null
	var mouth := body.get_node_or_null(^"CameraPivot/Head/Mouth") as Node3D
	if mouth == null:
		mouth = body.get_node_or_null(^"CameraPivot/Head") as Node3D
	return mouth if mouth != null else body


## Metres from our camera to the speaker's body; INF when either is missing.
func _distance_to(peer: int) -> float:
	var body := NetUtil.player_for_peer(peer) as Node3D
	var cam := net.camera() as Camera3D
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or cam == null:
		return INF
	return cam.global_position.distance_to(body.global_position)


func _free_idle() -> void:
	var now := Time.get_ticks_msec()
	for peer: int in _speakers.keys():
		var sp: Speaker = _speakers[peer]
		if sp.queue.is_empty() and now - sp.last_ms > SPEAKER_IDLE_MS:
			_free_speaker(peer)


func _free_speaker(peer: int) -> void:
	var sp: Speaker = _speakers.get(peer)
	if sp == null:
		return
	if is_instance_valid(sp.pos):
		sp.pos.queue_free()
	if is_instance_valid(sp.flat):
		sp.flat.queue_free()
	_speakers.erase(peer)


## a - b on the 16-bit sequence circle.
func _seq_diff(a: int, b: int) -> int:
	var d := (a - b) & 0xFFFF
	return d - 0x10000 if d >= 0x8000 else d


# ------------------------------------------------------------------ buses

## Our buses at the end of the layout, sending to Master (a bus can only send to one before it), with their filters
## (part A 4.1). Made again whenever the game loads another bus layout.
func _ensure_buses() -> void:
	_bus_check_queued = false
	for bus: StringName in [BUS_VOICE, BUS_RADIO, BUS_PHONE]:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, &"Master")
		for effect: Variant in _effects_for(bus):
			AudioServer.add_bus_effect(idx, effect as AudioEffect)


func _queue_bus_check() -> void:
	if _bus_check_queued:
		return
	_bus_check_queued = true
	_ensure_buses.call_deferred()


func _effects_for(bus: StringName) -> Array:
	var out: Array = []
	if bus == BUS_RADIO:
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 300.0
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 3400.0
		var crush := AudioEffectDistortion.new()
		crush.mode = AudioEffectDistortion.MODE_LOFI
		crush.drive = 0.25
		var comp := AudioEffectCompressor.new()
		comp.threshold = -18.0
		comp.ratio = 4.0
		var amp := AudioEffectAmplify.new()
		amp.volume_db = 3.0
		out.append_array([hp, lp, crush, comp, amp])
	elif bus == BUS_PHONE:
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 450.0
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 2800.0
		var comp := AudioEffectCompressor.new()
		comp.threshold = -20.0
		comp.ratio = 3.0
		out.append_array([hp, lp, comp])
	return out


## One speaker's jitter buffer and players.
class Speaker extends RefCounted:
	var peer := 0
	var queue := {}            # seq -> [route, PackedVector2Array]
	var next_seq := -1
	var started := false
	var first_ms := 0
	var last_ms := 0
	var pos: AudioStreamPlayer3D
	var pos_pb: AudioStreamGeneratorPlayback
	var pos_cap := 0
	var flat: AudioStreamPlayer
	var flat_pb: AudioStreamGeneratorPlayback
	var flat_cap := 0


## /root/HoodRPVoice. Exactly two RPC methods, the same names and modes as the server's (hood_rp_server
## modules/voice.gd): Godot matches an RPC by node path and its index in the node's sorted RPC list.
class VoiceNode extends Node:
	var owner_part   # the voice part; untyped so its own methods can be called

	@rpc("any_peer", "call_remote", "unreliable")
	func _v(_p: PackedByteArray) -> void:
		if not multiplayer.is_server():
			return   # client -> server only

	@rpc("authority", "call_remote", "unreliable")
	func _h(p: PackedByteArray) -> void:
		if multiplayer.get_remote_sender_id() != 1 or not is_instance_valid(owner_part):
			return
		owner_part._on_packet(p)
