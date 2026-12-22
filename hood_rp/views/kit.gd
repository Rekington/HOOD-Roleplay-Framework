extends Node
## Kit, client side: civilian and kitted modes (server: hood_rp_server modules/kit.gd, feature `kit`; docs/kit.md).
## MIT License, Copyright (c) 2026 Rekington. Shows and asks; the server decides who is kitted.
##
## - KIT on the Z menu (views/interact.gd; its only home since J81, K is kept for a vehicle menu) calls
##   Engine.get_meta(&"hood_rp_kit").toggle(), which sends kit {op: "toggle"}: kit up when civilian, put the gear away
##   when kitted (only after the server's wait), stop when kitting. The slice shows .menu_label() ("KIT UP", "PUT GEAR
##   AWAY", "STOP KITTING"); .mode() is the local mode.
## - kit_state from the server (your own): mode, seconds left, seconds (this kitting's total, from the weights of the
##   gear coming out or going away), the kit down wait (lock_left), and `stow` {"<slot>": id}. The stow
##   map goes on your own Player as meta hood_rp_stow, which patches/kit_holstered.gd reads: your own game then shows
##   no gun in your hands and fires nothing from a stowed slot (the server refuses it anyway). The hand is redrawn at
##   once (the same steps as the game's own holster).
## - Suspicion (J2): the server sets the level of a kitted player ("low", "medium", "high", kit_state level) from
##   what shows on them (worn, in the hands, guns on the body); this view only shows it. Your own: the game's wanted meter at the top of your HUD
##   shows level_title() in level_color() (DISGUISED - LOW SUSPICION green, INVESTIGATE - MEDIUM SUSPICION amber,
##   WANTED - HIGH SUSPICION red). Others: WANTED over the name tag when the shared row says w (high); police on duty
##   also get kit_levels {"<peer id>": level} and see every kitted player's level there.
## - Shared `kit` {"<peer id>": {s: "up" | "kitted" | "down", n: seconds, w: WANTED shows}}:
##     kitted, down: a WANTED label over that player's name tag (a copy of the game's own name tag Label3D, so it
##                   follows it into cars and fades with it behind walls, parts/names.gd), in the title font and the
##                   red of the game's own wanted meter. The game has no wanted state over other players' heads, so
##                   this label is the closest match. Your own name tag is hidden by the game, so your WANTED is the
##                   game's own wanted meter at the top of your HUD instead (patches/kit_hud_helpers.gd reads
##                   wanted_on() and wanted_line() here), held on and full for as long as you are kitted.
##     up, down:     the kitting pose and sounds on that body. Pose: the game's own `phone_idle` clip on the arms
##                   (hands busy in front of the chest; the game has no dressing clip), every frame like
##                   views/hands_up.gd; your own body also crouches (Player.crouch_hold, seen by everyone through the
##                   game's movement state): kneeling at your bag. Sounds at that body, heard nearby: a zipper and a
##                   cloth rustle (HOOD has no such sounds, so they are made here in code, see _make_sounds), the
##                   game's own rummage (dumpster_atm_interact) and, kitting up, the game's pistol reload click as
##                   the gear comes out. The cues fit the kitting time (cues()): a short kit (under 2 s, a lone
##                   pistol) is one zip and a click; a long one rummages in between.
## - Inventory (patches/kit_inventory_helpers.gd on ui/inventory_window.gd): the Kit and Disguise tabs read sets_on(),
##   sets() and mode() here and call assign() (also the item menu's Set as main set / Set as disguise); state_changed
##   tells them to refresh.
## - HUD (hood.ui.add_hud): while kitting, a centred line and bar ("KITTING UP", "PUTTING GEAR AWAY"). While kitted,
##   the game's wanted meter with one line under it: "Gear away in 0:42", then "K: put your gear away".
##
## Game pieces used: Player.inventory, hand.is_consuming, _apply_local_hand_item, _hand_item_id, _sync_local_body_item,
## _notify_held_tools, holster_changed, weapon_holstered, _sync_weapon_overlay, crouch_hold, name_tag, character,
## peer_id, is_local, is_dead, is_ragdolling (player/player.gd); CharacterVisual _ctl, _ensure_clip, _sync_overlay
## (characters/character_visual.gd); AnimGraph.is_built, set_upper_clip, arms_goal, torso_goal; Sfx.register,
## play_at (autoload/sfx.gd); UITheme fonts and colours; UIManager.is_chat_composing, gameplay_has_focus.

signal state_changed

const SHARE_KEY := "kit"
const META := &"hood_rp_kit"
const STOW_META := &"hood_rp_stow"
const ARMS_CLIP := &"phone_idle"
const RED := Color(0.86, 0.16, 0.14)   # the game's own WANTED_TEXT (ui/hud.gd)
const LEVELS := {"low": "DISGUISED - LOW SUSPICION", "medium": "INVESTIGATE - MEDIUM SUSPICION",
	"high": "WANTED - HIGH SUSPICION"}
const ZIP := &"hood_rp_zipper"
const CLOTH := &"hood_rp_cloth"
const RUMMAGE := &"dumpster_atm_interact"
const CLICK := &"pistol_reload"
const MIX_RATE := 22050
const SHORT_KIT := 2.0   # seconds: below this a kit is one zip (and a click kitting up)
const FILL_GAP := 1.3    # seconds between rummage and cloth cues in a long kit

var hood
var net: Node
var _table := {}            # "<peer id>" -> {s, n}
var _state := {}            # the last kit_state
var _state_ms := 0          # when it came (ticks ms)
var _labels := {}           # peer -> Label3D (WANTED, or the level for police on duty)
var _police_levels := {}    # "<peer id>" -> level (kit_levels: only sent to police on duty)
var _posed := {}            # character instance id -> weakref
var _clips := {}            # character instance id -> clip name
var _plays := {}            # peer -> {key, start_ms, n, list, next}
var _crouched: WeakRef = null
var _hud: Control
var _bar_box: Control
var _bar_label: Label
var _bar_fill: ColorRect
var _sounds_made := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	process_priority = 100   # after the bodies have animated this frame (like views/hands_up.gd)
	Engine.set_meta(META, self)
	net.on("kit_state", _on_state)
	net.on("kit_levels", func(d: Variant) -> void:
		_police_levels = (d as Dictionary).duplicate() if d is Dictionary else {})
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_table = value if value is Dictionary else {})
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_table = {}
			_state = {}
			_police_levels = {}
			_set_stow({})
			_uncrouch()
			state_changed.emit())
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	for peer: int in _labels.keys():
		_drop_label(peer)


# ------------------------------------------------------------------ for menus

## The local mode as the server last said: "civ", "up", "kitted" or "down".
func mode() -> String:
	return String(_state.get("mode", "civ")) if net != null and net.active else "civ"


## What a menu entry should say now.
func menu_label() -> String:
	match mode():
		"kitted":
			return "PUT GEAR AWAY"
		"up", "down":
			return "STOP KITTING"
	return "KIT UP"


## True while the game's own wanted meter should be held on for you (kitted, or putting the gear away).
func wanted_on() -> bool:
	var m := mode()
	return m == "kitted" or m == "down"


## Your suspicion level as the server last said ("low", "medium", "high"; "high" while it hasn't said yet).
func level() -> String:
	var got := String(_state.get("level", ""))
	return got if LEVELS.has(got) else "high"


## The wanted meter's title for your level.
func level_title() -> String:
	return level_title_of(level())


## The wanted meter's colour for your level.
func level_color() -> Color:
	return level_color_of(level())


static func level_title_of(lvl: String) -> String:
	return String(LEVELS.get(lvl, LEVELS["high"]))


## Green, amber (the game's own UITheme GOOD and WARN) or the red of the game's WANTED_TEXT.
static func level_color_of(lvl: String) -> Color:
	match lvl:
		"low":
			return UITheme.GOOD
		"medium":
			return UITheme.WARN
	return RED


## The line under the wanted meter: the time before you may put your gear away, then the key to do it.
func wanted_line() -> String:
	var m := mode()
	if m == "down":
		return "Putting your gear away"
	if m != "kitted":
		return ""
	var since := (Time.get_ticks_msec() - _state_ms) / 1000.0
	var left := maxf(float(_state.get("lock_left", 0.0)) - since, 0.0)
	if left > 0.0:
		return "Gear away in %s" % _clock(left)
	return "Hold %s, KIT: put your gear away" % _key_text()


## The inventory's Kit and Disguise tabs show (an RP server with kitting on; patches/kit_inventory_helpers.gd).
func sets_on() -> bool:
	return net != null and net.active and bool(_state.get("on", false))


## Your Kit and Disguise sets as the server last said: {kit: {"<slot>": {id, on, wear}}, disguise: {...}}. The server
## holds those pieces (not your pockets); on: worn now.
func sets() -> Dictionary:
	var got: Variant = _state.get("sets", {})
	return got if got is Dictionary else {}


## Puts a piece from your pockets (pocket slot `index`, -1 for any) into a Kit or Disguise slot, swapping out what it
## held; id "" takes the slot's piece back to your pockets. The server decides.
func assign(set_name: String, slot: int, id: String, index := -1) -> void:
	net.request("kit", {"op": "assign", "set": set_name, "slot": slot, "id": id, "index": index})


## Kit up / put away / stop (the server decides).
func toggle() -> void:
	if net.request("kit", {"op": "toggle"}):
		hood.log_info("kit toggle sent (%s)" % mode(), "hood_rp")


# ------------------------------------------------------------------ your own state

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_state = (data as Dictionary).duplicate(true)
	_state_ms = Time.get_ticks_msec()
	var stow: Variant = _state.get("stow", {})
	_set_stow(stow if stow is Dictionary else {})
	state_changed.emit()


## Puts the server's stow map on your own player and redraws the hand when it changed.
func _set_stow(stow: Dictionary) -> void:
	var me: Variant = UIManager.local_player if UIManager != null else null
	if not me is Player or not is_instance_valid(me):
		return
	var p: Player = me
	var old: Variant = p.get_meta(STOW_META) if p.has_meta(STOW_META) else {}
	if old is Dictionary and old == stow:
		return
	if stow.is_empty():
		p.remove_meta(STOW_META)
	else:
		p.set_meta(STOW_META, stow)
	_redraw_hand(p)


## The local steps of the game's own holster (Player._set_weapon_holstered), so the hand follows the stow at once.
func _redraw_hand(p: Player) -> void:
	if not p.is_node_ready() or p.inventory == null:
		return
	var consuming := p.hand != null and p.hand.has_method(&"is_consuming") and bool(p.hand.call(&"is_consuming"))
	if not consuming and p.has_method(&"_apply_local_hand_item") and p.has_method(&"_hand_item_id"):
		p.call(&"_apply_local_hand_item", p.call(&"_hand_item_id"))
	if p.has_method(&"_sync_local_body_item"):
		p.call(&"_sync_local_body_item")
	if p.has_method(&"_notify_held_tools"):
		p.call(&"_notify_held_tools", null if p.is_weapon_holstered() else p.inventory.selected_item())
	p.holster_changed.emit(p.weapon_holstered)
	if p.has_method(&"_sync_weapon_overlay"):
		p.call(&"_sync_weapon_overlay")


# ------------------------------------------------------------------ every frame

func _process(_delta: float) -> void:
	if net == null or not net.active:
		_release_all()
		if is_instance_valid(_hud):
			_hud.visible = false
		return
	var now := Time.get_ticks_msec()
	var stow: Variant = _state.get("stow", {})
	_set_stow(stow if stow is Dictionary else {})   # also after a respawn or a late body (no-op when unchanged)
	var bodies := {}
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body != null and body.is_inside_tree():
			bodies[body.peer_id] = body
	# WANTED labels
	for peer: int in _labels.keys():
		var row: Variant = _table.get(str(peer))
		if not bodies.has(peer) or not row is Dictionary or _shown_level(peer, row as Dictionary) == "":
			_drop_label(peer)
	var seen := {}
	for key: Variant in _table:
		var peer := int(str(key))
		var row: Variant = _table[key]
		if not row is Dictionary or not bodies.has(peer):
			continue
		var body: Player = bodies[peer]
		var lvl := _shown_level(peer, row as Dictionary)
		if lvl != "" and not body.is_local:
			_place_label(peer, body, lvl)
		var s := String((row as Dictionary).get("s", ""))
		if s == "up" or s == "down":
			_play(peer, body, s, float((row as Dictionary).get("n", 7.0)), now)
			if _pose(body):
				seen[(body.get(&"character") as Node).get_instance_id()] = true
		else:
			_plays.erase(peer)
	for peer: int in _plays.keys():
		if not _table.has(str(peer)):
			_plays.erase(peer)
	for id: int in _posed.keys():
		if not seen.has(id):
			var ref: WeakRef = _posed[id]
			_posed.erase(id)
			_clips.erase(id)
			_restore(ref.get_ref())
	var m := mode()
	if m == "up" or m == "down":
		_crouch()
	else:
		_uncrouch()
	_draw_hud(now)


static func _wanted(row: Dictionary) -> bool:
	var s := String(row.get("s", ""))
	return (s == "kitted" or s == "down") and bool(row.get("w", true))


## The level shown over this player's name tag: "high" (WANTED, everyone sees it), the level police on duty were
## sent, or "" for none.
func _shown_level(peer: int, row: Dictionary) -> String:
	var s := String(row.get("s", ""))
	if s != "kitted" and s != "down":
		return ""
	var lvl := String(_police_levels.get(str(peer), ""))
	if LEVELS.has(lvl):
		return lvl
	return "high" if _wanted(row) else ""


func _release_all() -> void:
	for peer: int in _labels.keys():
		_drop_label(peer)
	for id: int in _posed.keys():
		var ref: WeakRef = _posed[id]
		_restore(ref.get_ref())
	_posed.clear()
	_clips.clear()
	_plays.clear()
	_uncrouch()


# ------------------------------------------------------------------ WANTED over the head

## A WANTED Label3D made from the game's own name tag (size, billboard, outline) in the wanted meter's title font
## and red. lvl low or medium (police on duty only): that level's title and colour.
func make_wanted_label(tag: Label3D, lvl := "high") -> Label3D:
	var label := tag.duplicate(0) as Label3D
	label.name = "HoodRpWanted"
	label.set_script(null)
	_style_label(label, lvl)
	UITheme.apply_label3d(label, true)   # the title font, like the game's own wanted meter
	label.outline_modulate = Color(0.0, 0.0, 0.0, tag.outline_modulate.a)
	label.offset = Vector2(tag.offset.x, tag.offset.y + float(tag.font_size) * 1.15)
	return label


func _style_label(label: Label3D, lvl: String) -> void:
	label.text = "WANTED" if lvl == "high" or not LEVELS.has(lvl) else level_title_of(lvl)
	label.modulate = level_color_of(lvl)
	label.set_meta(&"hood_rp_level", lvl)


func _place_label(peer: int, body: Player, lvl := "high") -> void:
	var tag: Label3D = body.name_tag
	if tag == null or not is_instance_valid(tag) or tag.get_parent() == null:
		return
	var got: Variant = _labels.get(peer)   # Variant: the body may have been rebuilt and freed it
	var label: Label3D = null
	if is_instance_valid(got) and got is Label3D and (got as Label3D).get_parent() == tag.get_parent():
		label = got
	else:
		_drop_label(peer)
		label = make_wanted_label(tag, lvl)
		tag.get_parent().add_child(label)
		_labels[peer] = label
	if String(label.get_meta(&"hood_rp_level", "")) != lvl:
		_style_label(label, lvl)
	label.position = tag.position
	label.visible = tag.visible
	label.modulate.a = tag.modulate.a
	label.outline_modulate.a = tag.outline_modulate.a


func _drop_label(peer: int) -> void:
	var label: Variant = _labels.get(peer)
	_labels.erase(peer)
	if is_instance_valid(label) and label is Node:
		(label as Node).queue_free()


## How many WANTED labels are up now (for the self-test).
func wanted_count() -> int:
	return _labels.size()


# ------------------------------------------------------------------ the kitting pose

func _pose(body: Player) -> bool:
	if body.is_dead() or body.is_ragdolling():
		return false
	var character: Variant = body.get(&"character")
	if not character is Node or not is_instance_valid(character):
		return false
	var ctl: Variant = (character as Node).get(&"_ctl")
	if ctl == null or not (ctl as Object).has_method(&"is_built") or not bool(ctl.is_built()):
		return false
	var id := (character as Node).get_instance_id()
	var clip: StringName = _clips.get(id, &"")
	if clip == &"":
		clip = StringName((character as Node).call(&"_ensure_clip", ARMS_CLIP))
		if clip == &"":
			return false
		_clips[id] = clip
	ctl.set_upper_clip(clip, false)
	ctl.set(&"arms_goal", 1.0)
	ctl.set(&"torso_goal", 0.0)
	_posed[id] = weakref(character)
	return true


func _restore(character: Variant) -> void:
	if character is Node and is_instance_valid(character) and (character as Node).has_method(&"_sync_overlay"):
		(character as Node).call(&"_sync_overlay")


func _crouch() -> void:
	var me: Variant = UIManager.local_player
	if not me is Player or not is_instance_valid(me):
		return
	(me as Player).set(&"crouch_hold", true)
	_crouched = weakref(me)


func _uncrouch() -> void:
	if _crouched == null:
		return
	var me: Variant = _crouched.get_ref()
	_crouched = null
	if me is Player and is_instance_valid(me):
		(me as Player).set(&"crouch_hold", false)


# ------------------------------------------------------------------ the kitting sounds

func _play(peer: int, body: Player, s: String, n: float, now: int) -> void:
	var key := "%s|%s" % [s, n]
	var row: Dictionary = _plays.get(peer, {})
	if String(row.get("key", "")) != key:
		_make_sounds()
		row = {"key": key, "start_ms": now, "list": cues(s, maxf(n, 0.5)), "next": 0}
		_plays[peer] = row
	var list: Array = row["list"]
	var at := (now - int(row["start_ms"])) / 1000.0
	while int(row["next"]) < list.size() and at >= float((list[int(row["next"])] as Array)[0]):
		var cue: Array = list[int(row["next"])]
		row["next"] = int(row["next"]) + 1
		Sfx.play_at(cue[1], body, float(cue[2]), float(cue[3]) * randf_range(0.96, 1.04), 18.0, 3.0)


## The sounds of one kitting of n seconds, fitted to its length: [[second, sound, volume dB, pitch], ...] in time
## order. Kitting up: under SHORT_KIT one zip and the click of the gear coming out; longer, cloth, a zip, rummage
## and cloth in turn every FILL_GAP seconds through the middle, a zip and the click. Putting away is the same
## without the click: one zip when short.
static func cues(dir: String, n: float) -> Array:
	var up: bool = dir == "up"
	if n < SHORT_KIT:
		if up:
			return [[0.0, ZIP, -6.0, 1.1], [n * 0.85, CLICK, -14.0, 1.0]]
		return [[0.0, ZIP, -6.0, 1.05]]
	var out: Array = []
	if up:
		out.append([0.0, CLOTH, -4.0, 1.0])
		out.append([n * 0.15, ZIP, -6.0, 1.0])
	else:
		out.append([0.0, ZIP, -6.0, 1.05])
	var t := n * (0.3 if up else 0.2)
	var end := n * 0.75
	var rummage := true
	while t <= end:
		out.append([t, RUMMAGE, -12.0, 1.15] if rummage else [t, CLOTH, -5.0, 0.92])
		rummage = not rummage
		t += FILL_GAP
	if up:
		out.append([n * 0.8, ZIP, -6.0, 1.1])
		out.append([n * 0.95, CLICK, -14.0, 1.0])
	else:
		out.append([n * 0.88, ZIP, -6.0, 0.95])
	return out


## HOOD has no zipper or cloth sound, so both are made here once and registered in the game's own Sfx library:
## a zipper is a fast train of tiny clicks that speeds up as the slider runs; cloth is soft band-limited noise in
## three swishes.
func _make_sounds() -> void:
	if _sounds_made:
		return
	_sounds_made = true
	Sfx.register(ZIP, zipper_stream(), &"Sfx")
	Sfx.register(CLOTH, cloth_stream(), &"Sfx")


static func zipper_stream() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1401
	var length := 0.62
	var buf := PackedFloat32Array()
	buf.resize(int(length * MIX_RATE))
	var t := 0.04
	var gap := 0.012
	var click := int(0.004 * MIX_RATE)
	while t < length - 0.06:
		var first := int(t * MIX_RATE)
		var tone := rng.randf_range(2600.0, 3600.0)
		for k in click:
			var i := first + k
			if i >= buf.size():
				break
			var env := exp(-float(k) / (0.0007 * MIX_RATE))
			buf[i] += (rng.randf_range(-1.0, 1.0) * 0.65 + sin(TAU * tone * k / MIX_RATE) * 0.35) * env
		t += gap * rng.randf_range(0.85, 1.15)
		gap = maxf(0.0042, gap * 0.955)
	return _wav(buf, 0.75)


static func cloth_stream() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var length := 0.7
	var buf := PackedFloat32Array()
	buf.resize(int(length * MIX_RATE))
	var low := 0.0
	var lower := 0.0
	var swishes := [[0.12, 0.05, 1.0], [0.33, 0.07, 0.8], [0.52, 0.05, 0.9]]
	for i in buf.size():
		var x := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.35
		lower += (noise - lower) * 0.04
		var env := 0.0
		for sw: Array in swishes:
			var d := (x - float(sw[0])) / float(sw[1])
			env += float(sw[2]) * exp(-d * d)
		buf[i] = (low - lower) * env
	return _wav(buf, 0.9)


static func _wav(buf: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var top := 0.0001
	for v: float in buf:
		top = maxf(top, absf(v))
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	var fade := int(0.01 * MIX_RATE)
	for i in buf.size():
		var g := 1.0
		if i < fade:
			g = float(i) / fade
		elif i > buf.size() - fade:
			g = float(buf.size() - i) / fade
		data.encode_s16(i * 2, int(clampf(buf[i] / top * peak * g, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


# ------------------------------------------------------------------ HUD

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpKitHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud = root
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_bar_box = box
	_bar_label = _label("", UITheme.FONT_MD, UITheme.TEXT, true)
	box.add_child(_bar_label)
	var back := ColorRect.new()
	back.color = UITheme.PANEL_LIGHT
	back.custom_minimum_size = Vector2(320, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(back)
	_bar_fill = ColorRect.new()
	_bar_fill.color = UITheme.ACCENT
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.size = Vector2(0, 8)
	back.add_child(_bar_fill)
	root.visible = false
	return root


func _label(text: String, size: int, color: Color, title: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_label(l, title)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _draw_hud(now: int) -> void:
	if not is_instance_valid(_hud):
		return
	var m := mode()
	_hud.visible = m == "up" or m == "down"   # kitted: the game's own wanted meter (patches/kit_hud_helpers.gd)
	if not _hud.visible:
		return
	var since := (now - _state_ms) / 1000.0
	_bar_box.visible = true
	if _bar_box.visible:
		var total := float(_state.get("seconds", 1.0))
		var left := maxf(float(_state.get("left", 0.0)) - since, 0.0)
		_bar_label.text = ("KITTING UP" if m == "up" else "PUTTING GEAR AWAY") + "   (move to stop)"
		var parent := _bar_fill.get_parent() as Control
		_bar_fill.size = Vector2(parent.size.x * clampf(1.0 - left / maxf(total, 0.1), 0.0, 1.0), parent.size.y)


func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds != null and binds.has_method(&"key_text"):
		return String(binds.key_text("quick"))
	return "Z"


static func _clock(seconds: float) -> String:
	var s := int(ceil(seconds))
	return "%d:%02d" % [s / 60, s % 60]
