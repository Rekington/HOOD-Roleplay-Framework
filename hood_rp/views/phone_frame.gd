extends Node
## The frame around every phone screen on HOOD RP (J55): a strip on top with your name, your number and the time, and a
## bar at the bottom with Back, Home and Search. MIT License, Copyright (c) 2026 Rekington. Docs: docs/phone_kit.md.
##
## No game file is changed: the game's pages all fill PhoneWindow `_screen_fx` by their anchors, so giving that node a
## top and bottom offset makes room, and the strip and the bar are added beside it under the screen's Root. Off RP, and
## on the incoming call screen, the frame goes away and the phone is the game's own again.
##
## While the frame shows, the game's own status bars (home screen and app grid) and the "RMB Back" hints are hidden:
## the strip and the bar say the same. The right mouse button and the pad's B still go back as always.
##
## Who the strip names: your character. On a gang member's phone the nickname they chose, never their name. On a phone
## that isn't yours (seized) the owner's nickname, or the owner's name without a gang. Until the server has answered it
## shows the number alone, so a gang member's name never shows for a moment.
##
## Engine meta `hood_rp_phone_frame` is this node: identity() -> {name, number}, entry_of(phone) -> {strip, bar, back,
## home, search, name, number, clock, on}.

const META := &"hood_rp_phone_frame"
const STRIP_H := 26
const BAR_H := 38
const BUTTON_H := 32
const TICK := 0.25
const GANGS := "gangs"
const PHONES := "phones"
const INCOMING := &"incoming"
const PAD_LAST := &"pad_last"     # PadNav: never the first button the pad picks
const ASK_GAP_MS := 3000

var hood
var net: Node
var _Row: GDScript
var _entries: Array[Dictionary] = []
var _tick := 0.0
var _number := ""            # the number of the phone in hand
var _owner_name := ""        # whose phone this is when it isn't ours
var _gang: Dictionary = {}   # the last gang_state
var _asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	hood.phone.on_built(_on_built)
	net.on("phone_pick", _on_pick)
	net.on("phone_info", _on_info)
	net.on("phone_result", func(d: Variant) -> void:
		if d is Dictionary and bool((d as Dictionary).get("ok", false)) and String((d as Dictionary).get("action", "")) != "snap_start":
			_number = ""   # bought or snapped: another number
			_asked_ms = -100000)
	net.on("gang_state", func(d: Variant) -> void:
		if d is Dictionary:
			_gang = d
			_sync_all())
	net.active_changed.connect(func(_on: bool) -> void:
		_number = ""
		_owner_name = ""
		_gang = {}
		_asked_ms = -100000
		_sync_all())


func _exit_tree() -> void:
	for e: Dictionary in _entries:
		if is_instance_valid(e["phone"]):
			_show(e, false)
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _process(delta: float) -> void:
	for e: Dictionary in _entries:
		if is_instance_valid(e["phone"]) and bool(e["on"]) != _wanted(e):
			_sync(e)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	var open := false
	for e: Dictionary in _entries:
		if is_instance_valid(e["phone"]) and bool(e["phone"].get(&"is_open")):
			open = true
			_sync(e)
	if open:
		_ask()


# ------------------------------------------------------------------ who is on the strip

func _on_pick(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("ok", false)):
		return
	var d: Dictionary = data
	var was := _owner_name
	_number = String(d.get("number", ""))
	_owner_name = "" if bool(d.get("mine", true)) else String(d.get("owner_name", ""))
	if net.feature_on(GANGS) and (was != _owner_name or _gang.is_empty()):
		_gang = {}   # another phone: its gang, not the last one's
		net.request("gang", {"op": "state"})
	_sync_all()


func _on_info(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("ok", false)):
		return
	var d: Dictionary = data
	_number = String(d.get("in_hand", ""))
	_owner_name = "" if bool(d.get("mine", true)) else String(d.get("owner_name", ""))
	_sync_all()


## While the phone is open: ask for what the strip still misses, at most once per ASK_GAP_MS.
func _ask() -> void:
	if not net.active:
		return
	var now := Time.get_ticks_msec()
	if now - _asked_ms < ASK_GAP_MS:
		return
	if _number == "" and net.feature_on(PHONES):
		_asked_ms = now
		net.request("phone_info", {})
	if _gang.is_empty() and net.feature_on(GANGS):
		_asked_ms = now
		net.request("gang", {"op": "state"})


## What the strip says now.
func identity() -> Dictionary:
	return {"name": name_for(_gang, _owner_name, _own_name(), net.feature_on(GANGS)), "number": _number}


## The name on a phone. A gang member's phone says the nickname only; while gangs are on and the server hasn't said
## whether there is a gang, nothing ("").
static func name_for(gang_state: Dictionary, owner_name: String, own_name: String, gangs_on: bool) -> String:
	if gangs_on:
		if gang_state.is_empty():
			return ""
		var gang: Variant = gang_state.get("gang", {})
		if gang is Dictionary and not (gang as Dictionary).is_empty():
			return String(gang_state.get("nick", ""))
	return owner_name if owner_name != "" else own_name


func _own_name() -> String:
	var names: Variant = Engine.get_meta(&"hood_rp_names") if Engine.has_meta(&"hood_rp_names") else null
	if names is Object and is_instance_valid(names) and multiplayer.has_multiplayer_peer():
		var known := String((names as Object).call(&"name_of_peer", multiplayer.get_unique_id()))
		if known != "":
			return known
	var player: Variant = UIManager.local_player
	if player is Object and is_instance_valid(player):
		return String((player as Object).get(&"display_name")).strip_edges()
	return ""


# ------------------------------------------------------------------ the strip and the bar

func _on_built(phone, fx: Control) -> void:
	var root := fx.get_parent() as Control if fx != null else null
	if root == null:
		return
	for old: Dictionary in _entries:
		if old["phone"] == phone:
			return
	var strip := MarginContainer.new()
	strip.name = "HoodRpStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("margin_left", 12)
	strip.add_theme_constant_override("margin_right", 12)
	strip.add_theme_constant_override("margin_top", 4)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	strip.add_child(line)
	var who: Label = _Row.number_label("", 16, PhoneWindow.FG)
	who.name = "Name"
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(who)
	var number: Label = _Row.number_label("", 16, PhoneWindow.FG)
	number.name = "Number"
	line.add_child(number)
	var bars: Control = phone._make_signal_bars()
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bars)
	var clock: Label = _Row.number_label("", 16, PhoneWindow.FG)
	clock.name = "Clock"
	line.add_child(clock)
	root.add_child(strip)
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.offset_bottom = STRIP_H

	var bar := HBoxContainer.new()
	bar.name = "HoodRpBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 8)
	var e := {"phone": phone, "fx": fx, "strip": strip, "bar": bar, "name": who, "number": number, "bars": bars,
		"clock": clock, "on": false}
	for b: Array in [["back", "Back", _back], ["home", "Home", _home], ["search", "Search", _search]]:
		var btn: Button = _Row.bare((b[2] as Callable).bind(phone))
		btn.name = String(b[1])
		btn.custom_minimum_size = Vector2(0, BUTTON_H)
		btn.set_meta(PAD_LAST, true)
		var l: Label = _Row.label(hood.t(String(b[1])), 16, PhoneWindow.FG, true)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_Row.hold(btn, l)
		bar.add_child(btn)
		e[b[0]] = btn
	root.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_top = -BAR_H + 2
	bar.offset_bottom = -4
	strip.visible = false
	bar.visible = false
	_entries.append(e)
	_sync(e)


func entry_of(phone) -> Dictionary:
	for e: Dictionary in _entries:
		if e["phone"] == phone:
			return e
	return {}


func _wanted(e: Dictionary) -> bool:
	return net.active and StringName(e["phone"].get(&"_page")) != INCOMING


func _sync_all() -> void:
	_entries = _entries.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["phone"]))
	for e: Dictionary in _entries:
		_sync(e)


func _sync(e: Dictionary) -> void:
	var on := _wanted(e)
	if on != bool(e["on"]):
		_show(e, on)
	_hide_hints(e, on)   # every time: a rebuilt page brings its hint back
	if not on:
		return
	var id := identity()
	var who: Label = e["name"]
	var number: Label = e["number"]
	var clock: Label = e["clock"]
	var bars: Control = e["bars"]
	clock.text = GameState.clock_string()
	number.text = String(id["number"])
	number.visible = number.text != ""
	if who.text == String(id["name"]) and who.has_meta(&"room") and String(who.get_meta(&"room")) == number.text:
		return
	who.text = String(id["name"])
	who.set_meta(&"room", number.text)
	# A long name takes the signal bars' room first, then steps down to 14.
	var room := 320.0 - 24.0 - float(_Row.text_width("00:00", 16)) - 8.0
	if number.visible:
		room -= float(_Row.text_width(number.text, 16)) + 8.0
	var need := float(_Row.text_width(who.text, 16))
	bars.visible = need <= room - 24.0
	who.add_theme_font_size_override("font_size", 16 if need <= room else 14)


func _show(e: Dictionary, on: bool) -> void:
	e["on"] = on
	(e["strip"] as Control).visible = on
	(e["bar"] as Control).visible = on
	var fx: Control = e["fx"]
	fx.offset_top = STRIP_H if on else 0
	fx.offset_bottom = -BAR_H if on else 0
	_hide_hints(e, on)


## The game's status bars and back hints, and ours: hidden while the frame shows.
func _hide_hints(e: Dictionary, on: bool) -> void:
	var phone = e["phone"]
	var labels: Variant = phone.get(&"_name_labels")
	if labels is Array:
		for l: Variant in labels:
			if is_instance_valid(l) and l is Label and (l as Label).get_parent() != null:
				var status := (l as Label).get_parent().get_parent() as Control
				if status != null:
					status.visible = not on
	for page: StringName in [&"_menu", &"_jobs", &"_ipod"]:
		var box: Variant = phone.get(page)
		if box is VBoxContainer and (box as VBoxContainer).get_child_count() > 0:
			var last := (box as VBoxContainer).get_child(-1) as Control
			if last is MarginContainer:
				last.visible = not on
	if is_inside_tree():
		for hint: Node in get_tree().get_nodes_in_group(_Row.HINT_GROUP):
			if hint is Control:
				(hint as Control).visible = not on


# ------------------------------------------------------------------ the buttons

func _search_view() -> Object:
	var v: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _back(phone) -> void:
	var search := _search_view()
	if search != null and bool(search.call(&"is_up")):
		search.call(&"back")
		return
	phone._back_step()


## The app grid.
func _home(phone) -> void:
	var search := _search_view()
	if search != null and bool(search.call(&"is_up")):
		search.call(&"back")
	var layout: Variant = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout is Object and is_instance_valid(layout):
		(layout as Object).call(&"clear_came_from")
	phone.show_page(&"menu")


func _search(phone) -> void:
	var search := _search_view()
	if search == null:
		return
	if bool(search.call(&"is_up")):
		search.call(&"back")
	else:
		search.call(&"open_search", phone)
