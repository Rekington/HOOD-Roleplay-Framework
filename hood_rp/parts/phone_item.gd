extends Node
## The phone as an item (feature `phones`). See docs/phones.md. Shows and asks only: the server
## (hood_rp_server modules/phones.gd) decides who has a working phone and checks every request.
##
## - Registers the items `hood_rp_phone` and `hood_rp_phone_fried` on this client, the same way the server does, so
##   the game knows them in your pockets, on the ground and in storage. Keep the fields equal to the server's.
## - The phone gate: while RP and `phones` are on, the phone menu opens only if you carry a phone. Two patches ask
##   this node through `Engine.get_meta(&"hood_rp_phone_item")`:
##     patches/phones_toggle_gate.gd  UIManager.toggle_phone (the phone key, M): no phone -> the Phone counter
##                                    window below instead (phone_key() returns false)
##     patches/phones_open_gate.gd    JuicyWindow.open for window_id "phone" (every other way in: the inventory
##                                    sheet, a ring, another app's hood.phone.open): refused quietly
##   If the phone leaves your pockets while the menu is open (dropped, stolen, snapped), the menu closes.
## - Which phone opens (phone_pick): M opens your own phone (the server's default). Double-clicking a phone in the
##   inventory (patches/phones_double_click.gd, InventoryWindow._on_slot_double_clicked) opens that phone. A phone
##   that belongs to someone else (seized) opens as theirs: the server serves its texts, contacts and gang screen as
##   its owner's, and this node writes the owner's name top left over the game's own name labels while it is open.
##   Double-clicking a fried phone shows what is left of it (number, how and when it died, its gang).
##   A phone whose number was disabled turns into a fried phone the next time you try to open it ("No signal").
## - Snapping (Contacts > THIS PHONE > My phone, or Contacts > Messages > My phone): the server shares `phone_snaps` {"<peer>": "on" | "done"}. While "on", that
##   player's arms play the game's own two-handed hold clip (TP_Hold_Carry) over whatever they are doing; on "done"
##   the game's `destroy` sound plays at them.
## - The Phone counter (a game window, hood.ui.window): your first phone is free and is handed over anywhere; after
##   that a new phone (with a new number) is bought for cash only at the bank or at a hardware store, and the old
##   phone is disabled. The server says where you stand (phone_info) and does the sale (phone_buy).
##
## Game pieces used: UIManager.find_window / open / toggle_phone (autoload/ui_manager.gd), JuicyWindow.is_open /
## close (ui/juicy_window.gd); PhoneWindow._name_labels (ui/phone_window.gd `_refresh_status` fills them with the
## player's name); Player.inventory.slots (gameplay/inventory.gd, synced by the server), Player.character;
## CharacterVisual._ctl, _tp_clip, _sync_overlay and AnimGraph.set_upper_clip / arms_goal / torso_goal
## (characters/character_visual.gd, character_anim_tree.gd); NetUtil.player_for_peer; Sfx.play_at; ItemDB.has_item;
## hood.items.create, hood.ui.window / open / close / toast / style kit, hood.player() (loader api).

const FEATURE := "phones"
## Kastel network lore (server feature `kastel_network`, docs/kastel_network.md): the Kastel run every line in the
## city, so the counter speaks for them. Text only.
const LORE_FEATURE := "kastel_network"
const LORE_COUNTER := "Every line in this city runs on the Kastel network."
const LORE_FIRST := "Your first one is on the house."
const ITEM_ID := &"hood_rp_phone"
const FRIED_ID := &"hood_rp_phone_fried"
## Equal to hood_rp_server modules/phones.gd ITEM_FIELDS.
const ITEM_FIELDS := {
	"display_name": "Phone",
	"description": "A phone. Whoever holds it can read its texts. Left click in your hand to open it.",
	"category": 3,              # ItemData.Category.TOOL
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.12, 0.12, 0.13),
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 0,             # ItemData.MeshKind.BOX
	"mesh_size": Vector3(0.07, 0.14, 0.015),
}
## Equal to hood_rp_server modules/phones.gd FRIED_FIELDS.
const FRIED_FIELDS := {
	"display_name": "Fried phone",
	"description": "A dead phone. It won't turn on. Double-click to look it over.",
	"category": 3,
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.34, 0.24, 0.17),
	"icon_shape": 4,
	"mesh_kind": 0,
	"mesh_size": Vector3(0.07, 0.14, 0.015),
}
const SERIAL_KEY := "uses"
const WINDOW := &"hood_rp_phone_counter"
const SHARE_SNAPS := "phone_snaps"
const SNAP_CLIP := &"TP_Hold_Carry"   # characters/character_visual.gd TP_HOLD_CLIPS: both hands in front
const BREAK_SOUND := &"destroy"       # autoload/sfx.gd
const ASK_GAP_MS := 400
const WATCH_EVERY := 0.3

var hood
var net: Node
var _box: VBoxContainer = null
var _info := {}              # the server's last phone_info
var _note := ""              # the last answer to show in the window
var _busy := false
var _open_after := false     # open the phone menu once it can (a bought phone arrived, or a picked phone)
var _asked_ms := -100000
var _wait := 0.0
var _key_frame := -1      # the frame the phone key was last handled in
var _key_answer := true
var _view := {}           # the phone open now is someone else's: {serial, owner_name}; {} for your own
var _snaps := {}          # peer id -> "on" | "done", from the shared phone_snaps
var _posed := {}          # peer id -> true while we hold their arms in the snap clip


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	if not ItemDB.has_item(FRIED_ID):
		hood.items.create(FRIED_ID, FRIED_FIELDS, "hood_rp")
	Engine.set_meta(&"hood_rp_phone_item", self)
	hood.ui.window(WINDOW, "Phone", _build, {"width": 460, "on_open": func(_w: Node) -> void:
		_busy = false
		_draw(),
		"on_close": func(_w: Node) -> void: _note = ""})
	net.on("phone_info", _on_info)
	net.on("phone_result", _on_result)
	net.on("phone_pick", _on_pick)
	net.shared_changed.connect(_on_shared_changed)
	net.active_changed.connect(func(_on: bool) -> void:
		_info = {}
		_open_after = false
		_busy = false
		_view = {}
		_set_snaps({})
		hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_phone_item") and Engine.get_meta(&"hood_rp_phone_item") == self:
		Engine.remove_meta(&"hood_rp_phone_item")


# ------------------------------------------------------------------ the gate (patches/phones_*_gate.gd)

## Is the phone rule on here (RP server with `phones` on)?
func gate_on() -> bool:
	return net.active and net.feature_on(FEATURE)


## Do we carry a phone item (working or not: the server tells a dead phone apart)? Fried phones don't count.
func carries_phone() -> bool:
	return not _slots_with(ITEM_ID).is_empty()


## JuicyWindow.open for the phone window: may it open?
func may_open_phone() -> bool:
	return not gate_on() or carries_phone()


## The phone key (UIManager.toggle_phone): true lets the game toggle the phone. Without a phone the Phone counter
## opens (or closes, on a second press) instead.
func phone_key() -> bool:
	# One phone key press reaches toggle_phone twice in the same frame (UIManager and Player both listen); the game's own
	# frame check comes after this gate, so give the second call the first call's answer instead of toggling again.
	var frame := Engine.get_process_frames()
	if frame == _key_frame:
		return _key_answer
	_key_frame = frame
	_key_answer = _phone_key()
	return _key_answer


func _phone_key() -> bool:
	if not gate_on():
		return true
	var phone: Object = UIManager.find_window(&"phone")
	var phone_open := phone != null and bool(phone.get(&"is_open"))
	if carries_phone():
		if not phone_open:
			_pick(-1)   # M opens your own phone; sent before the apps ask for their data, so they get its view
		return true
	if phone_open:
		return true   # let the key close it
	var counter: Object = UIManager.find_window(WINDOW)
	if counter != null and bool(counter.get(&"is_open")):
		hood.ui.close(WINDOW)
		return false
	open_counter()
	return false


## InventoryWindow._on_slot_double_clicked (patches/phones_double_click.gd): a phone or a fried phone in this slot
## of our pockets? Ask the server to open that one. True when handled (the game's own double-click is skipped).
func open_slot(index: int) -> bool:
	if not gate_on():
		return false
	var row := _row(index)
	var id := StringName(String(row.get("id", "")))
	if id != ITEM_ID and id != FRIED_ID:
		return false
	_pick(index)
	_open_after = id == ITEM_ID
	return true


## Open the Phone counter and ask the server where we stand.
func open_counter() -> void:
	var now := Time.get_ticks_msec()
	if now - _asked_ms >= ASK_GAP_MS:
		_asked_ms = now
		_info = {}
		net.request("phone_info", {})
	hood.ui.open(WINDOW)
	_draw()


func _pick(slot: int) -> void:
	if slot < 0:
		_view = {}
	net.request("phone_pick", {"slot": slot})


## Every frame: the owner's name on a seized phone, and the snap pose. Every WATCH_EVERY: close the phone menu when
## the phone leaves our pockets; open it once a bought or picked phone is ready.
func _process(delta: float) -> void:
	if not _view.is_empty():
		_show_owner_name()
	if not _snaps.is_empty() or not _posed.is_empty():
		_pose_snappers()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = WATCH_EVERY
	if not gate_on():
		return
	if not _view.is_empty() and not _carries_serial(int(_view.get("serial", 0))):
		_view = {}   # the seized phone left our pockets: the server falls back to our own
	var has := carries_phone()
	var phone: Object = UIManager.find_window(&"phone")
	if phone == null:
		return
	if not has and bool(phone.get(&"is_open")):
		phone.call(&"close")
		hood.ui.toast(hood.t("You don't have a phone on you."), 2)
	elif has and _open_after:
		_open_after = false
		if bool(phone.get(&"is_open")):
			phone.call(&"close")   # another phone was open: reopen so every app asks again
			_open_after = true
		else:
			UIManager.open(&"phone")
			inventory_on_top()


## Escape closes the topmost window. A phone opened from the inventory lands above it, so Escape would close the phone
## first; the game's own order is phone below, inventory on top (UIManager.open_character_sheet). Put the inventory
## back on top: the first Escape closes it and leaves the phone, the second closes the phone.
func inventory_on_top() -> bool:
	var inv: Object = UIManager.find_window(&"inventory")
	var phone: Object = UIManager.find_window(&"phone")
	if inv == null or phone == null:
		return false
	var stack: Array = UIManager.open_stack
	var ii := stack.find(inv)
	var pi := stack.find(phone)
	if ii < 0 or pi < 0 or ii > pi:
		return false
	stack.remove_at(ii)
	stack.append(inv)
	return true


# ------------------------------------------------------------------ server answers

func _on_info(data: Variant) -> void:
	if not data is Dictionary:
		return
	_info = data
	_draw()


func _on_result(data: Variant) -> void:
	if not data is Dictionary or String((data as Dictionary).get("action", "")) != "buy":
		return
	_busy = false
	var d: Dictionary = data
	_note = String(d.get("reason", ""))
	if bool(d.get("ok", false)):
		hood.ui.close(WINDOW)
		_open_after = true
		return
	hood.ui.toast(_note, 2)
	_draw()


func _on_pick(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("busy", false)):
		return
	if bool(d.get("ok", false)):
		if bool(d.get("mine", true)):
			_view = {}
		else:
			_view = {"serial": int(d.get("serial", 0)), "owner_name": String(d.get("owner_name", ""))}
		return
	_open_after = false
	var fried: Variant = d.get("fried")
	var phone: Object = UIManager.find_window(&"phone")
	if fried is Dictionary and not (fried as Dictionary).is_empty():
		if phone != null and bool(phone.get(&"is_open")) and not carries_phone():
			phone.call(&"close")
		hood.ui.toast(_fried_text(String(d.get("reason", "")), fried), 0, 8.0)
		return
	# M on a phone that just lost its signal (now fried), or nothing working left: close the menu
	if int(d.get("slot", -1)) < 0 and phone != null and bool(phone.get(&"is_open")):
		phone.call(&"close")
	hood.ui.toast(String(d.get("reason", "")), 2)


## "No signal. ... Fried phone, was 555-0142. Snapped 2026-12-08 21:04. Gang: Vipers. Belonged to Jo Doe."
func _fried_text(reason: String, fried: Dictionary) -> String:
	var parts: Array[String] = []
	if reason != "":
		parts.append(reason)
	var number := String(fried.get("number", ""))
	parts.append(hood.t("Fried phone, was %s.") % number if number != "" else hood.t("Fried phone."))
	var how := String(fried.get("how", ""))
	var when := _when(int(fried.get("died", 0)))
	if how == "snapped":
		parts.append(hood.t("Snapped %s.") % when if when != "" else hood.t("Snapped."))
	elif how == "disabled":
		if _lore():
			parts.append(hood.t("The Kastel network dropped this line %s.") % when if when != "" else hood.t("The Kastel network dropped this line."))
		else:
			parts.append(hood.t("Taken out of service %s.") % when if when != "" else hood.t("Taken out of service."))
	var gang := String(fried.get("gang_name", ""))
	parts.append(hood.t("Gang: %s.") % gang if gang != "" else hood.t("No gang."))
	var owner_name := String(fried.get("owner_name", ""))
	if owner_name != "":
		parts.append(hood.t("Belonged to %s.") % owner_name)
	return " ".join(PackedStringArray(parts))


## The Kastel network lore is on (server feature `kastel_network`).
func _lore() -> bool:
	return net != null and net.feature_on(LORE_FEATURE)


## A unix time as local "2026-12-08 21:04", "" for 0.
func _when(unix: int) -> String:
	if unix <= 0:
		return ""
	if bool(_cdate().on()):   # the city's date, no real clock
		return _cdate().unix_day(unix, "")
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(unix + bias)
	return "%04d-%02d-%02d %02d:%02d" % [int(t["year"]), int(t["month"]), int(t["day"]), int(t["hour"]),
		int(t["minute"])]


# ------------------------------------------------------------------ a seized phone: the owner's name

## The game writes the local player's name into the phone's name labels (`_refresh_status`); while someone else's
## phone is open, write the owner's over it.
func _show_owner_name() -> void:
	var phone: Object = UIManager.find_window(&"phone")
	if phone == null or not bool(phone.get(&"is_open")):
		return
	var labels: Variant = phone.get(&"_name_labels")
	if not labels is Array:
		return
	var owner_name := String(_view.get("owner_name", ""))
	if owner_name == "":
		return
	for label: Variant in labels:
		if label is Label and is_instance_valid(label) and (label as Label).text != owner_name:
			(label as Label).text = owner_name


# ------------------------------------------------------------------ snapping: the pose and the sound

func _on_shared_changed(key: String, value: Variant) -> void:
	if key == SHARE_SNAPS:
		_set_snaps(value if value is Dictionary else {})


func _set_snaps(table: Dictionary) -> void:
	var next := {}
	for key: Variant in table:
		var peer := int(String(key))
		var state := String(table[key])
		if peer <= 0:
			continue
		if state == "done" and String(_snaps.get(peer, "")) != "done":
			_play_break(peer)
		next[peer] = state
	_snaps = next


func _pose_snappers() -> void:
	for peer: Variant in _posed.keys():
		if String(_snaps.get(peer, "")) != "on":
			_release(int(peer))
	for peer: Variant in _snaps:
		if String(_snaps[peer]) == "on":
			_hold_arms(int(peer))


## Put this player's arms in the snap clip. Done every frame because the game's own _sync_overlay (a weapon, a
## smoke, a rebuild) sets the arms again.
func _hold_arms(peer: int) -> void:
	var body: Object = _body_of(peer)
	if body == null:
		return
	var ctl: Object = body.get(&"_ctl")
	if ctl == null or not body.has_method(&"_tp_clip"):
		return
	var clip := StringName(String(body.call(&"_tp_clip", SNAP_CLIP)))
	if clip == &"":
		return
	ctl.call(&"set_upper_clip", clip, false)
	ctl.set(&"arms_goal", 1.0)
	ctl.set(&"torso_goal", 0.0)
	_posed[peer] = true


func _release(peer: int) -> void:
	_posed.erase(peer)
	var body: Object = _body_of(peer)
	if body != null and body.has_method(&"_sync_overlay"):
		body.call(&"_sync_overlay")


func _play_break(peer: int) -> void:
	var player := NetUtil.player_for_peer(peer)
	if player != null and is_instance_valid(player) and Sfx != null:
		Sfx.play_at(BREAK_SOUND, player, -6.0)


func _body_of(peer: int) -> Object:
	var player := NetUtil.player_for_peer(peer)
	if player == null or not is_instance_valid(player):
		return null
	var body: Variant = player.get(&"character")
	return body as Object if body is Object and is_instance_valid(body) else null


# ------------------------------------------------------------------ inventory

## Our pocket row at this index, {} if none.
func _row(index: int) -> Dictionary:
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return {}
	var slots: Array = player.inventory.slots
	if index < 0 or index >= slots.size() or not slots[index] is Dictionary:
		return {}
	return slots[index]


## Indexes of our pocket rows with this item id.
func _slots_with(id: StringName) -> Array[int]:
	var out: Array[int] = []
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return out
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Variant = slots[i]
		if row is Dictionary and String((row as Dictionary).get("id", "")) == String(id):
			out.append(i)
	return out


func _carries_serial(serial: int) -> bool:
	if serial <= 0:
		return false
	for i: int in _slots_with(ITEM_ID):
		if int(_row(i).get(SERIAL_KEY, 0)) == serial:
			return true
	return false


# ------------------------------------------------------------------ the Phone counter window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box
	_draw()


func _draw() -> void:
	if _box == null or not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_child(hood.ui.title(hood.t("PHONE")))
	if _info.is_empty():
		_box.add_child(hood.ui.text(hood.t("Checking...") if net.active else hood.t("Not on an RP server."), true))
		return
	if not bool(_info.get("ok", false)):
		_box.add_child(hood.ui.text(String(_info.get("reason", "")), true))
		return
	var state := String(_info.get("own_state", "none"))
	var own := String(_info.get("own", ""))
	var price := int(_info.get("price", 0))
	var where := String(_info.get("where", ""))
	match state:
		"first":
			if _lore():
				_box.add_child(hood.ui.text("%s %s" % [hood.t(LORE_COUNTER), hood.t(LORE_FIRST)]))
			else:
				_box.add_child(hood.ui.text(hood.t("You don't have your phone yet. Your first one is free.")))
			_box.add_child(hood.ui.text(hood.t("Your number: %s") % own, true))
			_box.add_child(hood.ui.button(hood.t("Take your phone"), _buy))
		"lost":
			_box.add_child(hood.ui.text(hood.t("You don't have your phone with you. Whoever holds it can read and send your texts from %s.") % own))
			_add_buy(price, where, true)
		_:
			_box.add_child(hood.ui.text(hood.t("You don't have a phone.")))
			_box.add_child(hood.ui.text(hood.t("Your number: %s") % (own if own != "" else "###"), true))
			_add_buy(price, where, false)
	if _note != "":
		_box.add_child(hood.ui.rule())
		_box.add_child(hood.ui.text(_note, true))


func _add_buy(price: int, where: String, disables_old: bool) -> void:
	var how: String = hood.t("A new phone comes with a new number.")
	if _lore():
		how = hood.t(LORE_COUNTER) + " " + hood.t("A new phone comes with a new number on it.")
	if disables_old:
		how += " " + hood.t("Your old phone is disabled: its number goes out of service and it goes dead in whoever's hands it is.")
	_box.add_child(hood.ui.text(how, true))
	if where != "":
		_box.add_child(hood.ui.button(hood.t("Buy a phone ($%d)") % price, _buy))
	else:
		_box.add_child(hood.ui.text(hood.t("Buy one at the bank or at a hardware store for $%d cash.") % price, true))


func _buy() -> void:
	if _busy:
		return
	_busy = true
	_note = hood.t("One moment...")
	if not net.request("phone_buy", {}):
		_busy = false
		_note = hood.t("Not connected to an RP server.")
	_draw()


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
