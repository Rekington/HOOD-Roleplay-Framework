extends Node
## Phone calls, client side (server feature `voice_calls`, with `voice`). By Rekington. All rights reserved (private test build, see LICENSE). Shows and asks; the
## server (hood_rp_server modules/calls.gd) decides everything. Design: docs/research/voice_radio_admin.md, part A
## 4.5 and part B 5. See docs/calls.md.
##
## No phone app of its own (the phone keeps nine icons): calls are placed from Contacts (views/contacts.gd: Recent,
## Your Friends, Your Gang, the dial pad, a player's file and the KASTEL Detection Firmware). Texts has no calls. Views
## reach this one through `Engine.get_meta(&"hood_rp_calls")`:
##   available() -> bool          calls are on on this server
##   in_call() -> bool            a call rings (either way) or is live
##   dial(who: String) -> bool    a number, or a contact or character name (the server resolves it)
##   dial_gang(key: String)       a gang member by their gang_state key: the server finds their phone, and every
##                                call_state of that call names them by nickname with `with` "gang:<key>", never a
##                                number
##   dial_firmware()              the KASTEL Detection Firmware: a real call (rings, connects, speaks, hangs up);
##                                its last call_state is ended, code "firmware", with `text` and `count`
##   hang_up(), answer()
##   signal state_changed(data)   every call_state from the server
##
## The call screen is the game's own incoming call page (phone_window.gd `_build_incoming`: INCOMING CALL, the name,
## the status line, ANSWER and HANG UP):
## - Incoming: `_start_ring(name, RING_HOLD)` exactly as the game does for its shop calls, so the page, the ring sound
##   every 1.6 s, opening the phone (or the game's "... is calling. Grab your phone." toast) are the game's. While our
##   call has the page, the two buttons' pressed connections are swapped to ours and put back after (the game's
##   _on_answer would answer a shop call). The game's ring timer is held up (its own "Missed call" toast names a
##   shop); the server ends the ring. A pad's answer key and Back call the game's handlers directly: we see the ring
##   stop and send our answer or decline instead (and clear the words the game typed).
## - Outgoing: the same page with "Calling..." and only HANG UP, the game's phone_dial sound once, then a quiet ring
##   back every RINGBACK_EVERY s.
## - Live: "Connected m:ss" in the status line, HANG UP. Talking is the voice key (parts/voice.gd); the server routes
##   it to the other phone (route CALL, phone-line bus).
## - The KASTEL Detection Firmware (call_state `firmware: true`): rings like an outgoing call, then live with no voice:
##   the game's own typewriter on the page (`_call_type`, the same typed words and clicks as the game's story and shop
##   calls after "Connected") types its line (`say`) into the body. The server hangs it up: the page keeps the line
##   with "Call ended." and CLOSE for END_SHOW s, and the answer (`text`) shows as a toast.
## - Ended: busy, declined and no answer play ui_error; hang ups play ui_close. After a missed call the caller's page
##   shows MESSAGE (opens the Texts conversation, where the server left "Missed call.") and CLOSE, for END_SHOW s.
## If the page can't be driven (another game call has it, or this game build lacks a piece), a small window built
## with the loader's game widgets (hood.ui.window) does the same job.
## Bystanders: call_ring_near {peer, on} plays the game's phone_ring at that player's body every NEAR_BEEP s.
##
## Requests: call_dial {to} or {gang}, call_answer {id}, call_hangup {id}, call_state {}. Pushes: call_state, call_ring_near.
## Game pieces used (all checked before use): UIManager.find_window / open / gameplay_active / has_blocking_window;
## PhoneWindow `_start_ring`, `_set_page`, `_show_home`, `_show_pickup_hint`, `close`, `is_open`, `_page`,
## `_ring_left`, `_ring_shop`, `_ring_story`, `_ring_opened`, `_answer_button`, `_hang_button`, `_incoming_name`,
## `_incoming_status`, `_incoming_body`, `_incoming_buttons`, `_call_type` (ui/phone_window.gd); Sfx.has_sound,
## play_ui, stop_ui, play_at (autoload/sfx.gd); NetUtil.player_for_peer (core/net_util.gd).

signal state_changed(data: Dictionary)

const MOD := "hood_rp"
const FEATURE := "voice_calls"
const FEATURE_VOICE := "voice"
const META := &"hood_rp_calls"
const TEXTS_META := &"hood_rp_texts"
const WINDOW := &"hood_rp_call"
const RING_HOLD := 600.0         # what the game's ring timer is held at while our call rings
const RINGBACK_EVERY := 3.0
const NEAR_BEEP := 1.6           # the game's own ring repeat (phone_window.gd _tick_ring)
const NEAR_MAX := 45.0           # a bystander ring stops by itself after this long without news
const END_SHOW := 6.0
const STATUS_EVERY := 0.5
const ASK_MAX := 64
const FIRMWARE_LINE := "KDF"      # server modules/calls.gd FIRMWARE_LINE
const GANG_PREFIX := "gang:"
const SND_RING := &"phone_ring"
const SND_DIAL := &"phone_dial"
const SND_ERROR := &"ui_error"
const SND_CLOSE := &"ui_close"
const SND_CLICK := &"ui_phone_click"
const ERROR_CODES := ["busy", "declined", "no_answer", "no_phone", "out", "self"]
const MESSAGE_CODES := ["busy", "declined", "no_answer", "no_phone"]

var hood
var net: Node
var last_state := {}             # the last call_state, whatever it was
var _call := {}                  # the call that rings or is live; {} when idle
var _ended := {}                 # an ended call still shown with MESSAGE / CLOSE
var _ended_left := 0.0
var _phone: Object = null        # the PhoneWindow whose incoming page we drive
var _hooks: Array = []           # [button, the game's Callable, ours, it was connected]
var _ring_local := false         # we started the game's ring on _phone
var _we_opened := false          # we opened the phone for an outgoing call
var _was_open := false
var _ringback := 0.0
var _ring_self := 0.0            # window mode: our own ring for an incoming call
var _near := {}                  # peer -> {beep, left}
var _live_at_ms := 0
var _call_said := ""             # what the KASTEL Detection Firmware said on this call
var _status_left := 0.0
var _use_window := false
var _closing_window := false
var _win_box: VBoxContainer
var _win_status: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Phone call", _build_window,
		{"width": 420, "on_open": _on_window_open, "on_close": _on_window_close})
	net.on("call_state", _on_state)
	net.on("call_ring_near", _on_ring_near)
	net.active_changed.connect(_on_active_changed)


func _exit_tree() -> void:
	_release()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ API for other views

func available() -> bool:
	return net.feature_on(FEATURE) and net.feature_on(FEATURE_VOICE)


func in_call() -> bool:
	return not _call.is_empty()


## Call a number, or a contact or character name. False when nothing was sent.
func dial(who: String) -> bool:
	if not available():
		hood.ui.toast(hood.t("Phone calls are off on this server."), 2)
		return false
	if in_call():
		hood.ui.toast(hood.t("You're already on a call."), 2)
		return false
	var to := who.strip_edges()
	if to == "":
		return false
	if not net.request("call_dial", {"to": to.left(ASK_MAX)}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return false
	_sfx(SND_CLICK, -12.0)
	return true


## Call a gang member by their key (Contacts > Your Gang). Their number never reaches this client.
func dial_gang(key: String) -> bool:
	return _send_dial({"gang": key.strip_edges().left(ASK_MAX)}) if key.strip_edges() != "" else false


## Call the KASTEL Detection Firmware (modules/phone_contacts.gd on the server): its answer is a call_state with code
## "firmware", `text` and `count`.
func dial_firmware() -> bool:
	return _send_dial({"to": FIRMWARE_LINE})


func _send_dial(data: Dictionary) -> bool:
	if not available():
		hood.ui.toast(hood.t("Phone calls are off on this server."), 2)
		return false
	if in_call():
		hood.ui.toast(hood.t("You're already on a call."), 2)
		return false
	if not net.request("call_dial", data):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return false
	_sfx(SND_CLICK, -12.0)
	return true


func hang_up() -> void:
	if _call.is_empty():
		return
	net.request("call_hangup", {"id": int(_call.get("id", 0))})


func answer() -> void:
	if _call.is_empty() or String(_call.get("role", "")) != "callee" or String(_call.get("state", "")) != "ringing":
		return
	net.request("call_answer", {"id": int(_call.get("id", 0))})


# ------------------------------------------------------------------ server

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	last_state = d
	state_changed.emit(d)
	var id := int(d.get("id", 0))
	var same := not _call.is_empty() and int(_call.get("id", 0)) == id
	match String(d.get("state", "")):
		"ringing":
			_call = d
			_ended = {}
			if same:
				return
			_call_said = ""
			if String(d.get("role", "")) == "callee":
				_ring_in(d)
			else:
				_sfx(SND_DIAL, -6.0)
				_ringback = RINGBACK_EVERY
				_show_out(d)
		"live":
			_call = d
			_ended = {}
			_live_at_ms = Time.get_ticks_msec() - int(float(d.get("seconds", 0.0)) * 1000.0)
			_show_live(d)
		"ended":
			if not _call.is_empty() and not same and id != 0:
				return   # an older call's news
			_call = {}
			_show_ended(d)
		"refused":
			var text := String(d.get("text", ""))
			if text != "":
				hood.ui.toast(text, 2)
			_sfx(SND_ERROR, -8.0)
		"idle":
			if not _call.is_empty():
				_call = {}
				_release()


func _on_ring_near(data: Variant) -> void:
	if not data is Dictionary:
		return
	var v: Variant = (data as Dictionary).get("peer")
	var peer := int(v) if (v is int or v is float) else 0
	if peer <= 0:
		return
	if bool((data as Dictionary).get("on", false)):
		_near[peer] = {"beep": 0.0, "left": NEAR_MAX}
	else:
		_near.erase(peer)


func _on_active_changed(on: bool) -> void:
	if on:
		return
	_call = {}
	_near.clear()
	_release()


# ------------------------------------------------------------------ the screens

## Incoming: the game's own ringing page.
func _ring_in(d: Dictionary) -> void:
	_release()
	_call = d
	var phone: Object = _phone_window()
	if _page_ok(phone):
		_phone = phone
		_hook(phone)
		_ring_local = true
		phone.call(&"_start_ring", String(d.get("name", "?")), RING_HOLD)
		return
	_ring_self = 0.0
	_open_window()


## Outgoing: the same page, "Calling...", only HANG UP.
func _show_out(d: Dictionary) -> void:
	var phone: Object = _phone_window()
	if not _page_ok(phone):
		_open_window()
		return
	_phone = phone
	_hook(phone)
	_dress(phone, String(d.get("name", "?")), hood.t("Calling..."), "", false, "HANG UP")
	_show_page(phone)


func _show_live(d: Dictionary) -> void:
	_ringback = 0.0
	_ring_self = 0.0
	_stop_ring_sound()
	var phone: Object = _phone if _valid(_phone) else null
	if phone != null and _ring_local:
		_ring_local = false
		phone.set(&"_ring_left", 0.0)
	var firmware := bool(d.get("firmware", false))
	if phone != null and _page_ok(phone):
		_dress(phone, String(d.get("name", "?")), _live_text(),
			"" if firmware else hood.t("Hold your voice key (V) to talk."), false, "HANG UP")
		if firmware:
			_type_words(phone, String(d.get("say", d.get("text", ""))))
		if bool(phone.get(&"is_open")):
			phone.call(&"_set_page", &"incoming")
		else:
			hood.ui.toast(hood.t("On a call with %s. Open your phone to hang up.") % String(d.get("name", "?")), 0)
	elif _use_window:
		_fill_window()
	else:
		_open_window()


func _show_ended(d: Dictionary) -> void:
	var code := String(d.get("code", ""))
	var text := String(d.get("text", ""))
	_ringback = 0.0
	_ring_self = 0.0
	_stop_ring_sound()
	if code == "moved":
		_release()   # the ringing phone left our hands: quietly
		return
	if code in ["firmware", "guide"]:   # the Kastel guide's calls end the same way (server modules/kastel_guide.gd)
		_firmware_ended(d)
		return
	if ERROR_CODES.has(code):
		_sfx(SND_ERROR, -8.0)
	elif code != "missed":
		_sfx(SND_CLOSE, -8.0)
	if text != "":
		hood.ui.toast(text, 2 if ERROR_CODES.has(code) else 0)
	var can_message := String(d.get("role", "")) == "caller" and MESSAGE_CODES.has(code) and _texts() != null \
		and String(d.get("with", "")) != "" and not String(d.get("with", "")).begins_with(GANG_PREFIX)
	if not can_message:
		_release()
		return
	_ended = d
	_ended_left = END_SHOW
	var phone: Object = _phone if _valid(_phone) else _phone_window()
	if _phone == null and _page_ok(phone):
		_phone = phone
		_hook(phone)
	if _valid(_phone) and _page_ok(_phone):
		_dress(_phone, String(d.get("name", "?")), text, "", true, "CLOSE", "MESSAGE")
		_show_page(_phone)
	elif _use_window:
		_fill_window()
	else:
		_release()


## The firmware said its line and hung up: the page keeps the line with "Call ended." and CLOSE, the answer as a toast.
func _firmware_ended(d: Dictionary) -> void:
	_sfx(SND_CLOSE, -8.0)
	var text := String(d.get("text", ""))
	if text != "":
		hood.ui.toast(text, 0)
	var said := _call_said if _call_said != "" else text
	_ended = d.duplicate()
	_ended["say"] = said
	_ended_left = END_SHOW
	var phone: Object = _phone if _valid(_phone) else null
	if phone != null and _page_ok(phone):
		_dress(phone, String(d.get("name", "?")), hood.t("Call ended."), said, false, "CLOSE")
		if bool(phone.get(&"is_open")):
			phone.call(&"_set_page", &"incoming")
	elif _use_window:
		_fill_window()
	else:
		_release()


## Types `words` into the page's body with the game's own typewriter (`_call_type`, ticked by the phone while the
## incoming page shows), as the game does for its story and shop calls once they connect. Plain text without it.
func _type_words(phone: Object, text: String) -> void:
	var words := _with_keys(text)
	_call_said = words
	var type_box: Variant = phone.get(&"_call_type")
	if type_box is Object and (type_box as Object).has_method(&"start"):
		(type_box as Object).call(&"start", words)
		(phone.get(&"_incoming_body") as Label).text = ""
		if phone is Node:
			(phone as Node).set_process(true)
	else:
		(phone.get(&"_incoming_body") as Label).text = words


## Sets the incoming page's words and buttons for our call.
func _dress(phone: Object, who: String, status: String, body: String, show_answer: bool, hang_text: String,
		answer_text := "ANSWER") -> void:
	(phone.get(&"_incoming_name") as Label).text = who
	(phone.get(&"_incoming_status") as Label).text = status
	var type_box: Variant = phone.get(&"_call_type")
	if type_box is Object and (type_box as Object).has_method(&"start"):
		(type_box as Object).call(&"start", "")
	(phone.get(&"_incoming_body") as Label).text = body
	var answer_btn := phone.get(&"_answer_button") as Button
	var hang_btn := phone.get(&"_hang_button") as Button
	answer_btn.visible = show_answer
	answer_btn.text = answer_text
	hang_btn.visible = true
	hang_btn.text = hang_text
	(phone.get(&"_incoming_buttons") as Control).visible = true
	if phone.has_method(&"_show_pickup_hint"):
		phone.call(&"_show_pickup_hint", false)


## Puts the incoming page up: at once when the phone is open, else opens the phone if nothing blocks it.
func _show_page(phone: Object) -> void:
	if bool(phone.get(&"is_open")):
		phone.call(&"_set_page", &"incoming")
		return
	if UIManager == null or not UIManager.gameplay_active or UIManager.has_blocking_window():
		return   # the toast told them; the page comes up when they open the phone (_process)
	UIManager.open(&"phone")
	_we_opened = true
	phone.call_deferred(&"_set_page", &"incoming")


## Gives the page back to the game: our connections out, its words and buttons as it builds them, home or closed.
func _release(keep_page := false) -> void:
	_stop_ring_sound()
	_ringback = 0.0
	_ring_self = 0.0
	_ended = {}
	var phone: Object = _phone
	_phone = null
	_unhook()
	if _valid(phone) and not _game_call_on(phone):
		if _ring_local:
			phone.set(&"_ring_left", 0.0)
		var answer_btn := phone.get(&"_answer_button") as Button
		var hang_btn := phone.get(&"_hang_button") as Button
		if answer_btn != null:
			answer_btn.visible = true
			answer_btn.text = "ANSWER"
		if hang_btn != null:
			hang_btn.visible = true
			hang_btn.text = "HANG UP"
		var status := phone.get(&"_incoming_status") as Label
		if status != null:
			status.text = "Calling..."
		var type_box: Variant = phone.get(&"_call_type")
		if type_box is Object and (type_box as Object).has_method(&"start"):
			(type_box as Object).call(&"start", "")   # the firmware's words stop typing
		var body := phone.get(&"_incoming_body") as Label
		if body != null:
			body.text = ""
		if not keep_page and bool(phone.get(&"is_open")) and _str(phone.get(&"_page")) == "incoming":
			if _we_opened or bool(phone.get(&"_ring_opened")):
				phone.set(&"_ring_opened", false)
				if phone.has_method(&"close"):
					phone.call(&"close")
			else:
				phone.call(&"_show_home")
	_ring_local = false
	_we_opened = false
	if _use_window:
		_use_window = false
		_closing_window = true
		hood.ui.close(WINDOW)
		_closing_window = false


func _live_text() -> String:
	var s := maxi(0, (Time.get_ticks_msec() - _live_at_ms) / 1000)
	return hood.t("Connected %d:%02d") % [s / 60, s % 60]


# ------------------------------------------------------------------ the game's buttons

func _hook(phone: Object) -> void:
	if not _hooks.is_empty():
		return
	for row: Array in [[&"_answer_button", &"_on_answer", _on_answer_pressed],
			[&"_hang_button", &"_on_hang_up", _on_hang_pressed]]:
		var btn := phone.get(row[0]) as Button
		if btn == null:
			continue
		var game_cb := Callable(phone, row[1])
		var ours: Callable = row[2]
		var had := btn.pressed.is_connected(game_cb)
		if had:
			btn.pressed.disconnect(game_cb)
		if not btn.pressed.is_connected(ours):
			btn.pressed.connect(ours)
		_hooks.append([btn, game_cb, ours, had])


func _unhook() -> void:
	for row: Array in _hooks:
		var btn: Variant = row[0]
		if not is_instance_valid(btn):
			continue
		var b := btn as Button
		var ours: Callable = row[2]
		var game_cb: Callable = row[1]
		if b.pressed.is_connected(ours):
			b.pressed.disconnect(ours)
		if bool(row[3]) and game_cb.is_valid() and not b.pressed.is_connected(game_cb):
			b.pressed.connect(game_cb)
	_hooks.clear()


func _on_answer_pressed() -> void:
	_sfx(SND_CLICK, -12.0)
	if not _ended.is_empty():
		_open_message()
		return
	answer()


func _on_hang_pressed() -> void:
	_sfx(SND_CLICK, -12.0)
	if not _ended.is_empty():
		_release()
		return
	hang_up()


## After a missed call: the Texts conversation with that number (the server put "Missed call." in it).
func _open_message() -> void:
	var with := String(_ended.get("with", ""))
	var texts = _texts()
	_release(true)
	if texts != null and with != "":
		texts.open_thread(null, with)


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_tick_near(delta)
	if _call.is_empty() and _ended.is_empty():
		_was_open = false
		return
	var phone: Object = _phone if _valid(_phone) else null
	if phone != null:
		if _game_call_on(phone):
			_lose_page()   # the game's own shop or story call took the page
			phone = null
		elif _ring_local:
			_watch_ring(phone)
	if not _ended.is_empty():
		_ended_left -= delta
		if _ended_left <= 0.0:
			_release()
			return
	var state := String(_call.get("state", ""))
	if state == "ringing" and String(_call.get("role", "")) == "caller":
		_ringback -= delta
		if _ringback <= 0.0:
			_ringback = RINGBACK_EVERY
			_sfx(SND_RING, -24.0)
	if _use_window and state == "ringing" and String(_call.get("role", "")) == "callee":
		_ring_self -= delta
		if _ring_self <= 0.0:
			_ring_self = NEAR_BEEP
			_sfx(SND_RING, -8.0)
	if phone != null:
		var open := bool(phone.get(&"is_open"))
		if open and not _was_open and not _ring_local:
			phone.call_deferred(&"_set_page", &"incoming")   # the phone came up again: back to the call
		_was_open = open
	_status_left -= delta
	if _status_left <= 0.0 and state == "live":
		_status_left = STATUS_EVERY
		if phone != null:
			(phone.get(&"_incoming_status") as Label).text = _live_text()
		if _use_window and is_instance_valid(_win_status):
			_win_status.text = _live_text()


## Our call rings on the game's page: hold its timer up, and catch the pad's answer and Back (they call the game's
## handlers directly, not the buttons).
func _watch_ring(phone: Object) -> void:
	var left: Variant = phone.get(&"_ring_left")
	if not left is float:
		return
	if float(left) > 0.0:
		if float(left) < RING_HOLD - 5.0:
			phone.set(&"_ring_left", RING_HOLD)
		return
	_ring_local = false
	var buttons := phone.get(&"_incoming_buttons") as Control
	if _str(phone.get(&"_page")) == "incoming" and buttons != null and not buttons.visible:
		# the game's _on_answer ran: clear the shop words it started typing, answer ours
		_dress(phone, String(_call.get("name", "?")), hood.t("Connecting..."), "", false, "HANG UP")
		answer()
	else:
		hang_up()


func _lose_page() -> void:
	_unhook()
	_phone = null
	_ring_local = false
	if not _call.is_empty():
		_open_window()


func _tick_near(delta: float) -> void:
	if _near.is_empty():
		return
	for peer: int in _near.keys():
		var e: Dictionary = _near[peer]
		e["left"] = float(e["left"]) - delta
		if float(e["left"]) <= 0.0:
			_near.erase(peer)
			continue
		e["beep"] = float(e["beep"]) - delta
		if float(e["beep"]) > 0.0:
			continue
		e["beep"] = NEAR_BEEP
		var body := NetUtil.player_for_peer(peer) as Node3D
		if body != null and is_instance_valid(body) and body.is_inside_tree() and Sfx != null and Sfx.has_sound(SND_RING):
			Sfx.play_at(SND_RING, body, -10.0, 1.0, 20.0, 4.0)


# ------------------------------------------------------------------ fallback window (game widgets)

func _open_window() -> void:
	_use_window = true
	var w: Object = UIManager.find_window(WINDOW) if UIManager != null else null
	if w != null and bool(w.get(&"is_open")):
		_fill_window()
	else:
		hood.ui.open(WINDOW)


func _build_window(box: VBoxContainer, _w: Node) -> void:
	_win_box = box


func _on_window_open(_w: Node) -> void:
	_fill_window()


## Closed with BACK or Esc: a ringing call is declined, a live one hung up.
func _on_window_close(_w: Node) -> void:
	if _closing_window or not _use_window:
		return
	_use_window = false
	if not _ended.is_empty():
		_ended = {}
		return
	hang_up()


func _fill_window() -> void:
	if not is_instance_valid(_win_box):
		return
	for child: Node in _win_box.get_children():
		_win_box.remove_child(child)
		child.queue_free()
	var shown: Dictionary = _call if not _call.is_empty() else _ended
	if shown.is_empty():
		_win_box.add_child(hood.ui.text(hood.t("No call."), true))
		return
	var state := String(shown.get("state", ""))
	var callee := String(shown.get("role", "")) == "callee"
	var cap := "INCOMING CALL" if callee and state == "ringing" else "PHONE CALL"
	_win_box.add_child(hood.ui.text(hood.t(cap), true))
	_win_box.add_child(hood.ui.text_label(String(shown.get("name", "?")), 22, Color(1, 1, 1)))
	var status := ""
	match state:
		"ringing":
			status = hood.t("Calling...")
		"live":
			status = _live_text()
		_:
			status = String(shown.get("text", ""))
	_win_status = hood.ui.text(status, true)
	_win_box.add_child(_win_status)
	var firmware := bool(shown.get("firmware", false))
	if firmware and state != "ringing":
		var said := _with_keys(String(shown.get("say", shown.get("text", ""))))
		if said != "":
			_win_box.add_child(hood.ui.text(said, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	if firmware and not _ended.is_empty() and _call.is_empty():
		row.add_child(hood.ui.button("CLOSE", _release))
	elif not _ended.is_empty() and _call.is_empty():
		row.add_child(hood.ui.button("MESSAGE", _open_message))
		row.add_child(hood.ui.button("CLOSE", _release))
	else:
		if callee and state == "ringing":
			row.add_child(hood.ui.button("ANSWER", answer))
		row.add_child(hood.ui.button("HANG UP", hang_up))
	_win_box.add_child(row)


# ------------------------------------------------------------------ helpers

func _phone_window() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


## Can our call use this phone's incoming page now? Every piece we touch must be there, and no game call may hold it.
func _page_ok(phone: Object) -> bool:
	if not _valid(phone):
		return false
	for method: StringName in [&"_start_ring", &"_set_page", &"_show_home"]:
		if not phone.has_method(method):
			return false
	if not phone.get(&"_answer_button") is Button or not phone.get(&"_hang_button") is Button:
		return false
	for label: StringName in [&"_incoming_name", &"_incoming_status", &"_incoming_body"]:
		if not phone.get(label) is Label:
			return false
	if not phone.get(&"_incoming_buttons") is Control or not phone.get(&"_ring_left") is float:
		return false
	if not phone.get(&"is_open") is bool:
		return false
	if _game_call_on(phone):
		return false
	return _ring_local or float(phone.get(&"_ring_left")) <= 0.0


## A shop or story call of the game's own rings or is on the page.
func _game_call_on(phone: Object) -> bool:
	return _str(phone.get(&"_ring_shop")) != "" or _str(phone.get(&"_ring_story")) != ""


func _valid(o: Variant) -> bool:
	return o != null and o is Object and is_instance_valid(o)


func _str(v: Variant) -> String:
	return String(v) if (v is String or v is StringName) else ""


func _texts():
	if not net.feature_on("messages") or not Engine.has_meta(TEXTS_META):
		return null
	var t = Engine.get_meta(TEXTS_META)
	return t if is_instance_valid(t) and t.has_method(&"open_thread") else null


## The Kastel guide's words name keys as tokens: the player's own binds go in (views/contacts.gd with_keys).
func _with_keys(text: String) -> String:
	var contacts: Variant = Engine.get_meta(&"hood_rp_contacts") if Engine.has_meta(&"hood_rp_contacts") else null
	return String(contacts.with_keys(text)) if is_instance_valid(contacts) and contacts.has_method(&"with_keys") else text


func _sfx(id: StringName, db: float) -> void:
	if Sfx != null and Sfx.has_sound(id):
		Sfx.play_ui(id, db)


func _stop_ring_sound() -> void:
	if Sfx != null and Sfx.has_method(&"stop_ui"):
		Sfx.stop_ui(SND_RING)
