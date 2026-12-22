extends Node
## Police, EMS and street radio, client side (Phase 3, server feature `voice_radio`). MIT, by Rekington.
## Design: docs/research/voice_radio_admin.md part B (phase 1). Server: hood_rp_server modules/radio.gd, which decides
## everything (who has a working radio, which channels, who may talk); this file shows and asks.
##
## - Registers the items `hood_rp_radio_police`, `hood_rp_radio_ems` and `hood_rp_radio_street` on this client, the
##   same fields as the server. Every radio works on its own network only, whoever carries it: a street radio has one
##   CREW channel, that of the gang it was issued for, shown as "<gang> crew".
## - A stolen police or EMS radio (state `stolen`, the server decides) shows as "Stolen police radio" with its service's
##   channels, until the police kill it or its service changes frequency (NO SIGNAL; never why).
## - Carrying more than one working radio: the others are listed under the channels, each with USE (`radio` {op: "use"}).
## - The radio window (F2: the InputMap action hood_rp_radio_menu from parts/binds.gd, else the physical F2 key; the
##   radio's only home since 2026-12-10): a game window (hood.ui.window) with the game's labels and text buttons. Top: the radio and
##   its serial, a status (ON, NO RADIO, OFF DUTY, DEAD, OFF) and the callsign. One row per channel the radio may
##   use: HEAR / MUTED (tap toggles), TALK (lit on exactly one row, tap moves it there), volume LOW / MID / HIGH.
##   GET RADIO when you are on duty without a working radio. Key hints at the bottom (the game's keycaps).
##   HEAR and TALK go to the server (`radio` {op: "tune"}); volume is this client's only, saved in
##   user://hood_mods/hood_rp/radio.json.
## - Push to talk on the radio (Caps Lock, hood_rp_radio_ptt) is sent by parts/voice.gd; this file tells it whether
##   the server gave us a talk channel (voice.radio_can_talk) and plays the squelch click (the game's own UI click) on
##   key down and key up. A key press while the radio can't talk plays the game's error sound and says why.
## - pocket_box(), holds_radio(), ask_state() and the signal `changed` were for F5's YOUR RADIO rows. F5 is the F3
##   menu's ME tab since 2026-12-10 and nothing draws them now (views/interact.gd refuses "radio" in MOVED_OUT).
## - Who is talking: a small stack top right (game font and theme, at most HUD_LINES lines), "DISPATCH  Ofc-142",
##   from the server's radio_talk notices, with a squelch click at the start and end of each transmission. Our own
##   transmissions are not listed. The talker's radio voice plays at the channel's volume (voice.radio_gain_db).
##   With the voice HUD loaded (views/voice_hud.gd, Engine meta hood_rp_voice_hud) that HUD draws these lines as
##   "Dispatch: Lt-239" with the rest of the voice feedback, from talkers(); this stack then stays empty.
##
## Messages: requests `radio` {op: "state" | "issue" | "tune" | "use"}; answers radio_state, radio_result, radio_talk
## (modules/radio.gd header).
##
## Game pieces used: hood.ui.window / open / close / toast / add_hud / rule, hood.items.create, hood.t (loader api);
## UITheme (make_label, apply_text_button, colours, font sizes), JuicyButton, InputHints.make_keycap (ui/);
## UIManager.find_window / is_chat_composing / gameplay_has_focus; Sfx.play_ui / has_sound (autoload/sfx.gd);
## ItemDB.has_item.

const MOD := "hood_rp"
const FEATURE := "voice_radio"
const CHANNEL := "radio"
const WINDOW := &"hood_rp_radio"
const MENU_ACTION := &"hood_rp_radio_menu"
const MENU_KEY := KEY_F2
const PTT_ACTION := &"hood_rp_radio_ptt"
const VOICE_ACTION := &"hood_rp_voice_ptt"
const ITEM_POLICE := &"hood_rp_radio_police"
const ITEM_EMS := &"hood_rp_radio_ems"
const ITEM_STREET := &"hood_rp_radio_street"
## Equal to hood_rp_server modules/radio.gd POLICE_FIELDS, EMS_FIELDS and STREET_FIELDS.
const POLICE_FIELDS := {
	"display_name": "Police radio",
	"description": "A department radio. Works while you are on police duty. F2 opens it, Caps Lock talks.",
	"category": 3,              # ItemData.Category.TOOL
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.08, 0.09, 0.12),
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 0,             # ItemData.MeshKind.BOX
	"mesh_size": Vector3(0.06, 0.18, 0.04),
}
const EMS_FIELDS := {
	"display_name": "EMS radio",
	"description": "A department radio. Works while you are on EMS duty. F2 opens it, Caps Lock talks.",
	"category": 3,
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.62, 0.64, 0.68),
	"icon_shape": 4,
	"mesh_kind": 0,
	"mesh_size": Vector3(0.06, 0.18, 0.04),
}
const STREET_FIELDS := {
	"display_name": "Street radio",
	"description": "A Kastel network radio, set to one gang's crew channel. F2 opens it, Caps Lock talks.",
	"category": 3,
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.22, 0.05, 0.06),
	"icon_shape": 4,
	"mesh_kind": 0,
	"mesh_size": Vector3(0.06, 0.18, 0.04),
}
const SETTINGS := "user://hood_mods/hood_rp/radio.json"
const VOLUMES := ["low", "mid", "high"]
const VOLUME_DB := {"low": -10.0, "mid": 0.0, "high": 5.0}
const VOLUME_TEXT := {"low": "LOW", "mid": "MID", "high": "HIGH"}
const HUD_LINES := 3
const TALK_STALE_MS := 25000      # a talker line with no end notice goes after this long
const GAINS_KEPT := 32            # volumes of past transmissions kept (parts/voice.gd radio_gain_db)
const KIND_NAMES := {"police": "Police radio", "ems": "EMS radio", "street": "Street radio"}
const STATUS_TEXT := {"no_radio": "NO RADIO", "off_duty": "OFF DUTY", "dead": "DEAD", "off": "OFF", "no_body": "...",
	"no_gang": "NO GANG", "no_signal": "NO SIGNAL"}
const WHY_TEXT := {
	"no_radio": "You carry no radio. Officers and medics on duty get one at the bank. Engineering level 3 earns a street radio.",
	"off_duty": "Your radio works only while you are on duty for its service.",
	"dead": "This radio no longer works: the police killed it, it was replaced, or its holder left the service.",
	"no_gang": "This radio needs a gang. Join or start one.",
	"no_signal": "Nothing but static.",
	"off": "Radios are off on this server.",
	"no_body": "Waiting for your character.",
}
const BLOCK_TEXT := {"dead": "You can't use the radio while dead.", "downed": "You can't talk on the radio while down.",
	"cuffed": "You can't reach your radio in cuffs.", "hands_up": "Put your hands down to use the radio.",
	"jailed": "No radio in jail.", "jammed": "Jammed."}

signal changed                  # the state, a status line or a volume changed (no listener since F5 moved)

var hood
var net: Node
var state := {}                 # the server's last radio_state
var _volume := {}               # channel id -> "low" | "mid" | "high"
var _box: VBoxContainer
var _hud: VBoxContainer
var _talkers: Array = []        # newest first: {channel, short, talker, callsign, at}
var _status := ""
var _key_was := false
var _sweep := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	if not ItemDB.has_item(ITEM_POLICE):
		hood.items.create(ITEM_POLICE, POLICE_FIELDS, MOD)
	if not ItemDB.has_item(ITEM_EMS):
		hood.items.create(ITEM_EMS, EMS_FIELDS, MOD)
	if not ItemDB.has_item(ITEM_STREET):
		hood.items.create(ITEM_STREET, STREET_FIELDS, MOD)
	Engine.set_meta(&"hood_rp_radio", self)
	_load_settings()
	hood.ui.window(WINDOW, "Radio", _build, {"width": 560, "on_open": _on_open})
	hood.ui.add_hud(_make_hud, MOD)
	net.on("radio_state", _on_state)
	net.on("radio_result", _on_result)
	net.on("radio_talk", _on_talk)
	net.active_changed.connect(func(on: bool) -> void:
		state = {}
		_talkers.clear()
		_update_voice()
		_draw_hud()
		if on:
			net.request(CHANNEL, {"op": "state"})
		else:
			hood.ui.close(WINDOW))
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" and net.active:
			net.request(CHANNEL, {"op": "state"}))
	_register_menu.call_deferred()   # views/interact.gd may load after this file


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_radio") and Engine.get_meta(&"hood_rp_radio") == self:
		Engine.remove_meta(&"hood_rp_radio")


# ------------------------------------------------------------------ for the selftest and other views

## The server gave us a talk channel and nothing blocks talking.
func can_talk() -> bool:
	return bool(state.get("on", false)) and String(state.get("tx", "")) != "" \
		and String(state.get("tx_block", "")) == ""


## A radio item is in your pockets (working, off duty or killed). Was F5's YOUR RADIO test; unused now.
func holds_radio() -> bool:
	if not net.feature_on(FEATURE) or state.is_empty():
		return false
	return bool(state.get("on", false)) or ["off_duty", "dead", "no_gang", "no_signal"].has(String(state.get("why", "")))


## Who talks on our channels now, newest first: [{channel, short, talker, callsign, at}]. talker is the voice id of this
## transmission (parts/voice.gd heard), never a player. Our own talk is not listed.
func talkers() -> Array:
	return _talkers.duplicate()


func ask_state() -> void:
	if net.active:
		net.request(CHANNEL, {"op": "state"})


## The radio in your pockets (was for F5, unused now): its name and status, then the channel rows of the radio window (HEAR / MUTED,
## TALK, volume), or why it can't be used now. `width` is the wrap width of the text lines.
func pocket_box(width: float) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var on := bool(state.get("on", false))
	var why := String(state.get("why", ""))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var title: String = hood.t(String(KIND_NAMES.get(String(state.get("kind", "")), "Radio")))
	if int(state.get("serial", 0)) > 0:
		title = "%s  #%d" % [title, int(state.get("serial", 0))]
	var title_label := _label(title, UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	var chip := "ON" if on else String(STATUS_TEXT.get(why, "OFF"))
	if on and String(state.get("tx_block", "")) != "":
		chip = "NO TALK"
	head.add_child(_label(hood.t(chip), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT if chip == "ON" else UITheme.ERROR, true))
	v.add_child(head)
	if not on:
		var l := _wrapped(hood.t(String(WHY_TEXT.get(why, "No working radio."))))
		l.custom_minimum_size = Vector2(width, 0)
		v.add_child(l)
		return v
	var block := String(state.get("tx_block", ""))
	if block != "":
		v.add_child(_label(hood.t(String(BLOCK_TEXT.get(block, "You can't talk on the radio now."))), UITheme.FONT_SM,
			UITheme.ERROR))
	var channels: Variant = state.get("channels", [])
	if channels is Array:
		for row_v: Variant in channels:
			if row_v is Dictionary:
				var row := _channel_row(row_v as Dictionary)
				row.name = "Channel_" + String((row_v as Dictionary).get("id", ""))
				v.add_child(row)
	return v


func open_window() -> void:
	if not net.feature_on(FEATURE):
		hood.ui.toast(hood.t("Radios are off on this server."), 2)
		return
	hood.ui.open(WINDOW)


# ------------------------------------------------------------------ keys

func _unhandled_input(event: InputEvent) -> void:
	if not net.active or not _menu_pressed(event):
		return
	if _is_open():
		hood.ui.close(WINDOW)
		get_viewport().set_input_as_handled()
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus() or _phone_typing():
		return
	get_viewport().set_input_as_handled()
	open_window()


func _menu_pressed(event: InputEvent) -> bool:
	if InputMap.has_action(MENU_ACTION):
		return event.is_action_pressed(MENU_ACTION)
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.physical_keycode == MENU_KEY


## Squelch clicks for our own key, and old talker lines.
func _process(delta: float) -> void:
	var voice: Object = _voice()
	var held: bool = bool(net.active) and voice != null and voice.has_method(&"radio_key_held") and bool(voice.call(&"radio_key_held"))
	if held != _key_was:
		_key_was = held
		if can_talk():
			_click()
		elif held and bool(state.get("on", false)):
			_sound(&"ui_error")
			var block := String(state.get("tx_block", ""))
			hood.ui.toast(hood.t(String(BLOCK_TEXT.get(block, "No talk channel on your radio."))), 2)
	_sweep += delta
	if _sweep >= 1.0:
		_sweep = 0.0
		var now := Time.get_ticks_msec()
		var before := _talkers.size()
		_talkers = _talkers.filter(func(t: Dictionary) -> bool: return now - int(t["at"]) < TALK_STALE_MS)
		if _talkers.size() != before:
			_draw_hud()


func _phone_typing() -> bool:
	var keys: Object = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.call(&"typing"))


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


# ------------------------------------------------------------------ server messages

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	state = (data as Dictionary).duplicate(true)
	if not bool(state.get("on", false)) and not _talkers.is_empty():
		_talkers.clear()
		_draw_hud()
	_update_voice()
	if _is_open():
		_refresh()
	changed.emit()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var ok := bool(d.get("ok", false))
	var text := String(d.get("text", ""))
	if String(d.get("op", "")) == "talk":
		_sound(&"ui_error")
		if text != "":
			hood.ui.toast(hood.t(text), 2)
		return
	_status = text
	if text != "" and not ok:
		hood.ui.toast(hood.t(text), 2)
	if _is_open():
		_refresh()
	changed.emit()


func _on_talk(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var talker := int(d.get("talker", 0))
	var channel := String(d.get("channel", ""))
	var own := bool(d.get("own", false))
	_talkers = _talkers.filter(func(t: Dictionary) -> bool: return int(t["talker"]) != talker)
	if bool(d.get("on", false)):
		if not own:
			_set_gain(talker, channel)
			_talkers.push_front({"channel": channel, "short": String(d.get("short", channel.to_upper())), "talker": talker,
				"callsign": String(d.get("callsign", "")), "at": Time.get_ticks_msec()})
			_click()
	elif not own:
		_click()
	_draw_hud()


## Tells parts/voice.gd whether Caps Lock may talk.
func _update_voice() -> void:
	var voice: Object = _voice()
	if voice != null and &"radio_can_talk" in voice:
		voice.set(&"radio_can_talk", can_talk())


func _set_gain(talker: int, channel: String) -> void:
	var voice: Object = _voice()
	if voice == null or not (&"radio_gain_db" in voice):
		return
	var gains: Variant = voice.get(&"radio_gain_db")
	if gains is Dictionary:
		if (gains as Dictionary).size() > GAINS_KEPT:   # every transmission has its own id
			(gains as Dictionary).clear()
			for t: Dictionary in _talkers:
				(gains as Dictionary)[int(t["talker"])] = float(VOLUME_DB.get(_volume_of(String(t["channel"])), 0.0))
		(gains as Dictionary)[talker] = float(VOLUME_DB.get(_volume_of(channel), 0.0))
		(gains as Dictionary)[0] = (gains as Dictionary)[talker]


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_status = ""
	net.request(CHANNEL, {"op": "state"})
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if state.is_empty():
		_box.add_child(_label(hood.t("Asking the server..."), UITheme.FONT_MD, UITheme.TEXT_MUTED))
		_foot()
		return
	var on := bool(state.get("on", false))
	var why := String(state.get("why", ""))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var title: String = hood.t("Radio")
	if on:
		title = _radio_title(state)
	var title_label := _label(title, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	var chip := "ON" if on else String(STATUS_TEXT.get(why, "OFF"))
	if on and String(state.get("tx_block", "")) != "":
		chip = "NO TALK"
	var chip_label := _label(hood.t(chip), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT if chip == "ON" else UITheme.ERROR, true)
	chip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(chip_label)
	_box.add_child(head)
	if not bool(state.get("feature", false)):
		_box.add_child(_wrapped(hood.t(String(WHY_TEXT["off"]))))
		_foot()
		return
	if not on:
		_box.add_child(_wrapped(hood.t(String(WHY_TEXT.get(why, "No working radio.")))))
		_add_get_button()
		_foot()
		return
	_box.add_child(_label(hood.t("Callsign: %s") % String(state.get("callsign", "")), UITheme.FONT_SM, UITheme.TEXT_DIM))
	var block := String(state.get("tx_block", ""))
	if block != "":
		_box.add_child(_label(hood.t(String(BLOCK_TEXT.get(block, "You can't talk on the radio now."))), UITheme.FONT_SM,
			UITheme.ERROR))
	_box.add_child(hood.ui.rule())
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	var channels: Variant = state.get("channels", [])
	if channels is Array:
		for row_v: Variant in channels:
			if row_v is Dictionary:
				rows.add_child(_channel_row(row_v as Dictionary))
	_box.add_child(rows)
	_box.add_child(hood.ui.rule())
	_add_others()
	_add_get_button()
	_box.add_child(_hint_row(PTT_ACTION, "Caps Lock", hood.t("talk on %s") % _tx_name()))
	_box.add_child(_hint_row(VOICE_ACTION, "V", hood.t("talk nearby")))
	_foot()


## "Police radio  #5003", "Stolen police radio  #5003".
func _radio_title(r: Dictionary) -> String:
	var kind := String(r.get("kind", ""))
	var title: String = hood.t(String(KIND_NAMES.get(kind, "Radio")))
	if bool(r.get("stolen", false)) and kind != "street":
		title = hood.t("Stolen EMS radio") if kind == "ems" else hood.t("Stolen police radio")
	return "%s  #%d" % [title, int(r.get("serial", 0))]


## The other working radios in your pockets, each with USE.
func _add_others() -> void:
	var others: Variant = state.get("others", [])
	if not others is Array or (others as Array).is_empty():
		return
	for v: Variant in others:
		if not v is Dictionary:
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		var l := _label(_radio_title(v as Dictionary), UITheme.FONT_MD, UITheme.TEXT_MUTED, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		var serial := int((v as Dictionary).get("serial", 0))
		h.add_child(_chip(hood.t("USE"), true, func() -> void: net.request(CHANNEL, {"op": "use", "serial": serial})))
		_box.add_child(h)
	_box.add_child(hood.ui.rule())


## GET RADIO, while the server would hand us one of our own.
func _add_get_button() -> void:
	if not bool(state.get("can_issue", false)):
		return
	_box.add_child(_text_button(hood.t("GET RADIO"), func() -> void:
		_status = hood.t("Asking for a radio...")
		net.request(CHANNEL, {"op": "issue"})
		_refresh()))


func _channel_row(r: Dictionary) -> Control:
	var id := String(r.get("id", ""))
	var hear := bool(r.get("hear", false))
	var tx := bool(r.get("tx", false))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var name_label := _label(String(r.get("name", id)), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT if tx else (
		UITheme.TEXT if hear else UITheme.TEXT_MUTED), true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(name_label)
	h.add_child(_chip(hood.t("HEAR") if hear else hood.t("MUTED"), hear, _toggle_hear.bind(id)))
	h.add_child(_chip(hood.t("TALK"), tx, _set_tx.bind(id)))
	var vol := _volume_of(id)
	h.add_child(_chip(hood.t(String(VOLUME_TEXT[vol])), vol != "low", _cycle_volume.bind(id)))
	return h


func _toggle_hear(id: String) -> void:
	if String(state.get("tx", "")) == id:
		_status = hood.t("You always hear the channel you talk on.")
		_refresh()
		if not _is_open():   # outside the radio window there is no status line
			hood.ui.toast(_status, 0)
		return
	var hear: Array = []
	var channels: Variant = state.get("channels", [])
	if channels is Array:
		for row_v: Variant in channels:
			if not row_v is Dictionary:
				continue
			var row: Dictionary = row_v
			var rid := String(row.get("id", ""))
			var on := bool(row.get("hear", false))
			if rid == id:
				on = not on
			if on:
				hear.append(rid)
	net.request(CHANNEL, {"op": "tune", "hear": hear})


func _set_tx(id: String) -> void:
	if String(state.get("tx", "")) == id:
		return
	net.request(CHANNEL, {"op": "tune", "tx": id})


func _cycle_volume(id: String) -> void:
	var i := VOLUMES.find(_volume_of(id))
	_volume[id] = VOLUMES[(i + 1) % VOLUMES.size()]
	_save_settings()
	for t: Dictionary in _talkers:
		if String(t["channel"]) == id:
			_set_gain(int(t["talker"]), id)
	_refresh()
	changed.emit()


func _tx_name() -> String:
	var tx := String(state.get("tx", ""))
	var channels: Variant = state.get("channels", [])
	if channels is Array:
		for row_v: Variant in channels:
			if row_v is Dictionary and String((row_v as Dictionary).get("id", "")) == tx:
				return String((row_v as Dictionary).get("name", tx))
	return tx


func _foot() -> void:
	_box.add_child(hood.ui.rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	var status := _label(_status, UITheme.FONT_SM, UITheme.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(status)
	foot.add_child(_label(hood.t("%s or Esc closes") % _key_text("radio_menu", "F2"), UITheme.FONT_SM, UITheme.TEXT_MUTED))
	_box.add_child(foot)


# ------------------------------------------------------------------ who is talking (HUD)

func _make_hud() -> Control:
	var box := VBoxContainer.new()
	box.name = "HoodRpRadioTalkers"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -380.0
	box.offset_right = -24.0
	box.offset_top = 140.0
	box.add_theme_constant_override("separation", 2)
	_hud = box
	_draw_hud()
	return box


func _draw_hud() -> void:
	if not is_instance_valid(_hud):
		return
	for child in _hud.get_children():
		_hud.remove_child(child)
		child.queue_free()
	if Engine.has_meta(&"hood_rp_voice_hud"):
		return   # views/voice_hud.gd shows the talkers
	for i in mini(_talkers.size(), HUD_LINES):
		var t: Dictionary = _talkers[i]
		var l := _label("%s  %s" % [String(t["short"]), String(t["callsign"])], UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_hud.add_child(l)


# ------------------------------------------------------------------ settings and pieces

func _volume_of(channel: String) -> String:
	var v := String(_volume.get(channel, "mid"))
	return v if VOLUMES.has(v) else "mid"


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	if parsed is Dictionary and (parsed as Dictionary).get("volume") is Dictionary:
		var vols: Dictionary = (parsed as Dictionary)["volume"]
		for key: Variant in vols:
			var v := str(vols[key])
			if VOLUMES.has(v):
				_volume[str(key)] = v


func _save_settings() -> void:
	DirAccess.make_dir_recursive_absolute(SETTINGS.get_base_dir())
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"volume": _volume}, "\t"))
	f.close()


func _register_menu() -> void:
	var menu: Object = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	menu.call(&"add", "radio", {"label": "RADIO", "who": "self", "order": 80, "feature": FEATURE,
		"run": func(_peer: int) -> void: open_window()})


func _voice() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_voice") if Engine.has_meta(&"hood_rp_voice") else null
	return v if v != null and is_instance_valid(v) else null


func _key_text(id: String, fallback: String) -> String:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return str(binds.call(&"key_text", id)) if binds != null and binds.has_method(&"key_text") else fallback


## The squelch click: the game's own phone click, else its UI click.
func _click() -> void:
	if _has_sound(&"ui_phone_click"):
		_sound(&"ui_phone_click")
	else:
		_sound(&"ui_click")


func _has_sound(id: StringName) -> bool:
	return Sfx != null and (not Sfx.has_method(&"has_sound") or bool(Sfx.call(&"has_sound", id)))


func _sound(id: StringName) -> void:
	if _has_sound(id) and Sfx.has_method(&"play_ui"):
		Sfx.call(&"play_ui", id)


## A key hint: the game's keycap for the action (or the key name), then what it does.
func _hint_row(action: StringName, fallback: String, what: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	if InputMap.has_action(action):
		var cap: Control = InputHints.make_keycap(String(action), UITheme.FONT_SM)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cap)
	else:
		h.add_child(_label(fallback, UITheme.FONT_SM, UITheme.ACCENT_BRIGHT, true))
	var l := _label(what, UITheme.FONT_SM, UITheme.TEXT_DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## A chip: the game's text button, bright when lit.
func _chip(text: String, lit: bool, on_press: Callable) -> Button:
	var b := _text_button(text, on_press)
	b.add_theme_color_override("font_color", UITheme.ACCENT_BRIGHT if lit else UITheme.TEXT_MUTED)
	return b


func _text_button(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


func _wrapped(text: String) -> Label:
	var l := _label(text, UITheme.FONT_SM, UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	return l


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
