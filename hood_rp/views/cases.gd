extends Node
## Cargo cases and courier hires on the client (features `cargo_cases`, `courier_hire`). MIT, by Rekington.
## Server side: hood_rp_server/modules/cases.gd and courier_hire.gd (message shapes there). Design: docs/cases.md.
## Shows and asks only: the server checks every request.
##
## - Registers the three case items (hood_rp_case_s / _m / _l) the same way the server does, so saved rows and
##   pickups of them are known here. Keep KINDS and FIELDS equal to the server's.
## - The O key (parts/binds.gd action hood_rp_case_open, rebindable in F5 > CONTROLS): the case you hold, the
##   case your look prompt is on, else the nearest case in front of you within REACH: cases {op: "open", node}.
## - The U key (case_send): the same case, sent to your bank. The server says what a courier costs from where it stands
##   (courier_hire {op: "quote", node} -> courier_hire_quote) and the phone shows it with YES and NO
##   (views/jobs_levels.gd, page "send"). Nothing is booked before YES.
## - Case window: the case's rows (TAKE), your pockets (PUT), who you trust (REMOVE), FORCE IT OPEN when the server
##   says your tool fits its lock (J22 tiers: lockpick, advanced lockpick, drill), and an on-duty officer's lookup.
##   Flex (J22): O on the case in your own hands shows it read only (cases_state flex: true); set it down to move things.
## - J93: a case is a bag with a code. A locked case asks for it (four digits, hidden as you type, sent to the server
##   once and kept nowhere here); right, and it opens. Whoever knows the code has LOCK / UNLOCK; the owner also has SET
##   CODE / CHANGE CODE, in the open case and, for a forgotten code, where it asks.
## - J93, forcing: FORCE IT OPEN starts it and the server runs the clock (10 to 40 s). A bar at the bottom shows how far
##   it is and you stay crouched at the case; walking off stops it. Everybody near hears it: the game's lockpick sound
##   again and again, or its drill, at the case (cases_noise).
## - J22 follow-up: whoever carries a case flexes it, and the server shows it to the people near them too (shown_by),
##   unless it is locked. An unlocked case of someone else's opens read only (FORCE IT OPEN when your tool
##   fits). The owner also has GIVE AWAY by character name. Z on a person: GIVE YOUR CASE, and
##   for an officer DEMAND CASE UNLOCK (gift_to, demand_unlock). The small Case window ASK_WINDOW answers a gift
##   (ACCEPT / DECLINE) or an officer's demand (UNLOCK IT / REFUSE): cases_gift, cases_demand.
## - J58 packed rigs: the window lists the packed machines (UNPACK) and what the server says you could pack from where
##   you stand (PACK: the prop in your hands, a rack in your pockets, a printer or miner on a rack shelf in reach, or
##   why not). LOOK AGAIN asks for the case again after you pick something up or walk to the rack.
## - Your cases and the courier's hires are phone pages, drawn by views/jobs_levels.gd under the Courier job
##   (Jobs > Courier > My cases, Hires; 2026-12-10, they were game windows before). This file keeps their data and
##   asks the server: cases_state() / ask_list(), report_stolen / report_found;
##   hires_state() / ask_hires(), jobs(), contracts(role), lost(), quote(), deliver(uid, cash, fee), withdraw(id),
##   take_job(id, bond),
##   hire_cancel(id); the signal `changed` redraws the pages.
## - J22 bank deliveries (server courier_hire.gd): the owner books a case for delivery to their bank (deliver), any
##   courier takes the job (take_job) and hands the case in at the bank clerk. A failed delivery is offered back by
##   the KASTEL Network in its Contacts thread (views/contacts.gd shows the answers the server sends).
## - lines_for(target_id): [detail, extra] for the look prompt of a case ("Duffel bag, 3 of 12", "[O] Open case"),
##   for the prompt patch (hood_rp/patches/plates_prompt.gd once it asks this view too).
##
## For other views: Engine.get_meta(&"hood_rp_cases") is this node: open_cases() and open_hires(phone = null) open
## the phone pages, give_access(peer), gift_to(peer), demand_unlock(peer), and the data calls above (the customer's own deliveries are
## contracts("customer"), for the Services app).
##
## Game pieces used: ItemDB.has_item / get_item, ItemData.is_carry_only / is_placeable; hood.items.derive / create;
## hood.ui window / open / close / text / title / rule / button / toast; UIManager.local_player, find_window,
## gameplay_has_focus, is_chat_composing; Player.interaction.focused, Player.carry.holding, Player.inventory.slots;
## ItemPickup.item_id.

const META := &"hood_rp_cases"
const CASE_WINDOW := &"hood_rp_case"
const ASK_WINDOW := &"hood_rp_case_ask"   # J22 follow-up: a gift to accept, or an officer's demand to unlock
const REACH := 3.0
const AIM_CONE := 0.7
const KINDS := {
	"s": {"id": "hood_rp_case_s", "name": "Duffel bag", "bases": ["money_bag"], "tint": Color(0.2, 0.22, 0.25)},
	"m": {"id": "hood_rp_case_m", "name": "Cargo box", "bases": ["job_parcel", "money_bag"],
		"tint": Color(0.45, 0.36, 0.24)},
	"l": {"id": "hood_rp_case_l", "name": "Strongbox", "bases": ["cash_safe", "job_parcel", "money_bag"],
		"tint": Color(0.3, 0.32, 0.35)},
}
const NOISE_GAP_MS := 2600   # the server repeats cases_noise every 2 s; the drill stops this long after the last one
const FIELDS := {
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"carry_only": true,
}
const SIZE_ORDER := ["s", "m", "l"]
const CODE_DIGITS := 4

var hood
var net: Node
## The case list, the hires or the offer changed (the phone pages in views/jobs_levels.gd redraw).
signal changed

var _case := {}            # the last cases_state {view: "case"}
var _list := {}            # the last cases_state {view: "list"}
var _quote := {}           # the last courier_hire_quote: the case you want sent, and what it costs
var _hires := {}           # the last courier_hire_state
var _case_box: VBoxContainer
var _watched: Object = null
var _ask := {}             # the last cases_gift (kind "gift") or cases_demand (kind "demand")
var _ask_box: VBoxContainer
var _gift_name: LineEdit
var _code_field: LineEdit      # the code being typed (secret)
var _force := {}               # while forcing a lock: {seconds, name, from_ms}
var _force_hud: Control
var _force_label: Label
var _force_back: ColorRect
var _force_fill: ColorRect
var _crouched: WeakRef = null  # the body we keep crouched while forcing
var _drills := {}              # pickup path -> {player: AudioStreamPlayer3D, until_ms}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_register_items()
	hood.ui.window(CASE_WINDOW, "Case", func(b: VBoxContainer, _w: Node) -> void: _case_box = b,
		{"width": 540, "on_open": _on_case_open, "on_close": _on_case_close})
	net.on("cases_state", _on_state)
	net.on("cases_result", _on_result)
	net.on("cases_noise", _on_noise)
	hood.ui.add_hud(_make_force_hud, "hood_rp")
	net.on("courier_hire_state", _on_hire_state)
	net.on("courier_hire_quote", _on_quote)
	hood.ui.window(ASK_WINDOW, "Case", func(b: VBoxContainer, _w: Node) -> void: _ask_box = b,
		{"width": 420, "on_open": func(_w: Node) -> void: _draw_ask()})
	net.on("cases_gift", func(data: Variant) -> void: _on_ask(data, "gift"))
	net.on("cases_demand", func(data: Variant) -> void: _on_ask(data, "demand"))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_case = {}
			_list = {}
			_hires = {}
			_quote = {}
			_set_force({})
			hood.ui.close(CASE_WINDOW)
			hood.ui.close(ASK_WINDOW)
			changed.emit())


func _exit_tree() -> void:
	_set_force({})
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _register_items() -> void:
	for size: String in KINDS:
		var kind: Dictionary = KINDS[size]
		var id := StringName(String(kind["id"]))
		if ItemDB.has_item(id):
			continue
		var fields := FIELDS.duplicate()
		fields["display_name"] = String(kind["name"])
		fields["tint"] = kind["tint"]
		var item = null
		var base := _pick_base(kind["bases"])
		if base != &"":
			item = hood.items.derive(base, id, fields, "hood_rp")
		if item == null:
			hood.items.create(id, fields, "hood_rp")


static func _pick_base(bases: Array) -> StringName:
	for base: Variant in bases:
		var id := StringName(String(base))
		if not ItemDB.has_item(id):
			continue
		var item = ItemDB.get_item(id)
		if item != null and item.is_carry_only() and not item.is_placeable():
			return id
	return &""


static func size_of_item(item_id: Variant) -> String:
	for size: String in KINDS:
		if String(KINDS[size]["id"]) == String(item_id):
			return size
	return ""


# ------------------------------------------------------------------ for other views

## Opens the phone on Jobs > Courier > My cases (views/jobs_levels.gd open_page).
func open_cases() -> void:
	_open_page("cases")


## Opens the phone on Jobs > Courier > Hires.
func open_hires(_phone: Variant = null) -> void:
	_open_page("hires")


func _open_page(sub: String) -> void:
	var jobs: Object = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	if jobs != null and is_instance_valid(jobs) and jobs.has_method(&"open_page"):
		jobs.call(&"open_page", "courier", sub)
	else:
		hood.ui.toast(hood.t("Open the Jobs app on your phone: Courier."), 0)


# ------------------------------------------------------------------ data and asks for the phone pages

## The last cases_state {view: "list"}: {on, cases: [{uid, name, used, max, where, contract, stolen}], prices, rows}.
func cases_state() -> Dictionary:
	return _list


func ask_list() -> void:
	if net.active and net.feature_on("cargo_cases"):
		net.request("cases", {"op": "list"})


func report_stolen(uid: String) -> void:
	net.request("cases", {"op": "stolen", "uid": uid})


func report_found(uid: String) -> void:
	net.request("cases", {"op": "found", "uid": uid})


## The case kind's name and slots ("Duffel bag", 12).
func kind_name(size: String) -> String:
	return String(KINDS[size]["name"]) if KINDS.has(size) else size


func rows_of(size: String) -> int:
	return _rows_of(size)


func open_key_text() -> String:
	return _key_text()


## The last courier_hire_state: {on, courier, jobs, contracts, lost} (server courier_hire.gd _send_state).
func hires_state() -> Dictionary:
	return _hires


func ask_hires() -> void:
	if net.active and net.feature_on("courier_hire"):
		net.request("courier_hire", {"op": "state"})


## Bank deliveries waiting for a courier (couriers only): [{id, name, where, at, fee, other}].
func jobs() -> Array:
	var rows: Variant = _hires.get("jobs", [])
	return rows if rows is Array else []


## Deliveries where we are `role` ("courier" or "customer"; "" = all).
func contracts(role: String) -> Array:
	var out: Array = []
	var rows: Variant = _hires.get("contracts", [])
	if rows is Array:
		for c: Variant in rows:
			if not c is Dictionary:
				continue
			if role == "" or String((c as Dictionary).get("role", "")) == role:
				out.append(c)
	return out


## Our cases lost on a failed delivery: [{id, name, state, price, items}].
func lost() -> Array:
	var rows: Variant = _hires.get("lost", [])
	return rows if rows is Array else []


## Book one of our cases for delivery to our bank. The server sets the fee and takes nothing: it is paid at pick up, by
## card, or in cash if we ask for it here (`cash`) and the courier says yes there.
func deliver(uid: String, cash := false, fee := -1) -> void:
	net.request("courier_hire", {"op": "post", "uid": uid, "cash": cash, "fee": fee})


## The case the phone asks about now, {} for none: {uid, name, where, fee, why, why_card, why_cash}.
func quote() -> Dictionary:
	return _quote


func drop_quote() -> void:
	_quote = {}


func withdraw(id: String) -> void:
	net.request("courier_hire", {"op": "withdraw", "id": id})


## `bond`: the bond the page showed (jobs()[].bond). Without it the server tells the bond first and wants a second ask.
func take_job(id: String, bond := -1) -> void:
	net.request("courier_hire", {"op": "accept", "id": id, "bond": bond})


func hire_cancel(id: String) -> void:
	net.request("courier_hire", {"op": "cancel", "id": id})


func give_access(peer: int) -> void:
	net.request("cases", {"op": "access", "give": true, "to": peer})


## Z on a player: GIVE YOUR CASE (the case in your hands or next to you) and, for an officer, DEMAND CASE UNLOCK.
func gift_to(peer: int) -> void:
	net.request("cases", {"op": "gift", "to": peer})


func demand_unlock(peer: int) -> void:
	net.request("cases", {"op": "demand", "to": peer})


func _on_ask(data: Variant, kind: String) -> void:
	if not data is Dictionary:
		return
	_ask = (data as Dictionary).duplicate()
	_ask["kind"] = kind
	if _is_open(ASK_WINDOW):
		_draw_ask()
	else:
		hood.ui.open(ASK_WINDOW)


func _draw_ask() -> void:
	if not is_instance_valid(_ask_box):
		return
	_clear(_ask_box)
	if _ask.is_empty():
		return
	var id := String(_ask.get("id", ""))
	var gift := String(_ask.get("kind", "")) == "gift"
	var text := ""
	if gift:
		_ask_box.add_child(hood.ui.title("A case for you"))
		text = hood.t("%s wants to give you their %s (%d things inside). It would be yours.") % [
			String(_ask.get("from", "?")), String(_ask.get("name", "case")).to_lower(), int(_ask.get("used", 0))]
	else:
		_ask_box.add_child(hood.ui.title("Police"))
		text = hood.t("Officer %s tells you to unlock your case. Refuse, and they may take it.") % String(
			_ask.get("from", "?"))
	var line: Label = hood.ui.text(text)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask_box.add_child(line)
	var op := "gift_answer" if gift else "demand_answer"
	var row := HBoxContainer.new()
	row.add_child(hood.ui.button("ACCEPT" if gift else "UNLOCK IT", func() -> void:
		net.request("cases", {"op": op, "id": id, "yes": true})
		_ask = {}
		hood.ui.close(ASK_WINDOW)))
	row.add_child(hood.ui.button("DECLINE" if gift else "REFUSE", func() -> void:
		net.request("cases", {"op": op, "id": id, "yes": false})
		_ask = {}
		hood.ui.close(ASK_WINDOW)))
	_ask_box.add_child(row)


## For the look prompt patch: [detail, extra] when target_id is the Interactable of a case, else [].
func lines_for(target_id: int) -> Array:
	if not net.feature_on("cargo_cases"):
		return []
	var target: Object = instance_from_id(target_id) if target_id != 0 else null
	if not target is Node:
		return []
	var pickup: Node = (target as Node).get_parent()
	if pickup == null or not pickup is ItemPickup or size_of_item((pickup as ItemPickup).item_id) == "":
		return []
	var size := size_of_item((pickup as ItemPickup).item_id)
	var detail: String = hood.t(String(KINDS[size]["name"]))
	var marks: Variant = net.shared("case_marks", {})
	var mark: Variant = (marks as Dictionary).get(String(pickup.get_path())) if marks is Dictionary else null
	if mark is Array and (mark as Array).size() == 2:
		var rows := _rows_of(size)
		detail = hood.t("%s, %d of %d") % [detail, int(mark[1]), rows] if rows > 0 else detail
	var keys: String = "[%s]  %s" % [_key_text(), hood.t("Open case")]
	if net.feature_on("courier_hire"):
		keys += "    [%s]  %s" % [send_key_text(), hood.t("Send to the bank")]
	return [detail, keys]


# ------------------------------------------------------------------ the O key

func _unhandled_input(event: InputEvent) -> void:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return
	var send := bool(binds.pressed(event, "case_send"))
	if not send and not bool(binds.pressed(event, "case_open")):
		return
	if not net.active or not net.feature_on("cargo_cases") or (send and not net.feature_on("courier_hire")):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	var pickup := _case_in_reach()
	if pickup == null:
		return
	get_viewport().set_input_as_handled()
	if send:
		net.request("courier_hire", {"op": "quote", "node": String(pickup.get_path())})
		return
	_case = {}
	net.request("cases", {"op": "open", "node": String(pickup.get_path())})


## The case in our hands, else the one the look prompt is on, else the nearest in front of us within REACH.
func _case_in_reach() -> Node:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return null
	var carry = me.get(&"carry")
	if carry != null:
		var held: Variant = carry.get(&"holding")
		if held is ItemPickup and is_instance_valid(held) and size_of_item((held as ItemPickup).item_id) != "":
			return held
	var controller = me.get(&"interaction")
	var focused: Variant = controller.get(&"focused") if controller != null else null
	if focused is Node and is_instance_valid(focused):
		var host: Node = (focused as Node).get_parent()
		if host is ItemPickup and size_of_item((host as ItemPickup).item_id) != "":
			return host
	var cam := net.camera() as Camera3D
	if cam == null:
		return null
	var look := -cam.global_transform.basis.z
	var best: Node = null
	var best_score := INF
	for node: Node in get_tree().get_nodes_in_group(&"pickup"):
		if not node is ItemPickup or size_of_item((node as ItemPickup).item_id) == "":
			continue
		var at: Vector3 = (node as Node3D).global_position
		var distance: float = (me as Node3D).global_position.distance_to(at)
		if distance > REACH:
			continue
		var angle := look.angle_to(at - cam.global_position)
		if angle > AIM_CONE:
			continue
		var score := angle + distance * 0.1
		if score < best_score:
			best_score = score
			best = node
	return best


func send_key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("case_send")) if binds != null and binds.has_method(&"key_text") else "U"


func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("case_open")) if binds != null and binds.has_method(&"key_text") else "O"


# ------------------------------------------------------------------ messages

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	match String(d.get("view", "")):
		"case":
			if bool(d.get("closed", false)):
				if String(_case.get("uid", "")) == String(d.get("uid", "")) or _case.is_empty():
					_case = {}
					hood.ui.close(CASE_WINDOW)
				return
			_case = d.duplicate(true)
			if _is_open(CASE_WINDOW):
				_draw_case()
			else:
				hood.ui.open(CASE_WINDOW)
		"list":
			_list = d.duplicate(true)
			changed.emit()
		"force":
			_set_force(d if bool(d.get("on", false)) else {})


## Every line also arrives as a toast from the server; this only refreshes screens.
func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	if String((data as Dictionary).get("op", "")) == "hire":
		ask_hires()


## What sending this case costs: the phone comes up with it.
func _on_quote(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("ok", false)):
		return
	_quote = (data as Dictionary).duplicate(true)
	ask_hires()
	_open_page("send")


func _on_hire_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_hires = (data as Dictionary).duplicate(true)   # a new job is announced by the server's own alert
	changed.emit()


# ------------------------------------------------------------------ forcing a lock (J93)

## {} ends it. Shows only: the server decides when the lock gives.
func _set_force(d: Dictionary) -> void:
	_force = {}
	if not d.is_empty():
		_force = {"seconds": maxf(float(d.get("seconds", 10)), 1.0), "name": String(d.get("name", "Case")),
			"from_ms": Time.get_ticks_msec()}
		hood.ui.close(CASE_WINDOW)
	if is_instance_valid(_force_hud):
		_force_hud.visible = not _force.is_empty()
	var me = UIManager.local_player
	if not _force.is_empty() and me != null and is_instance_valid(me) and me is Player and not bool(me.get(&"crouch_hold")):
		me.set(&"crouch_hold", true)
		_crouched = weakref(me)
	elif _force.is_empty() and _crouched != null:
		var body: Object = _crouched.get_ref()
		_crouched = null
		if body != null:
			body.set(&"crouch_hold", false)


## The same bar as kitting up (views/kit.gd): a line and a bar at the bottom.
func _make_force_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpCaseHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_force_label = hood.ui.text("", false)
	_force_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_force_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_force_label)
	_force_back = ColorRect.new()
	_force_back.color = UITheme.PANEL_LIGHT
	_force_back.custom_minimum_size = Vector2(320, 8)
	_force_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_force_back)
	_force_fill = ColorRect.new()
	_force_fill.color = UITheme.ACCENT
	_force_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_force_fill.size = Vector2(0, 8)
	_force_back.add_child(_force_fill)
	root.visible = not _force.is_empty()
	_force_hud = root
	return root


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for path: String in _drills.keys():
		var row: Dictionary = _drills[path]
		if now >= int(row["until_ms"]) or not is_instance_valid(row["player"]):
			if is_instance_valid(row["player"]):
				(row["player"] as Node).queue_free()
			_drills.erase(path)
	if _force.is_empty() or not is_instance_valid(_force_hud):
		return
	var done := clampf((now - int(_force["from_ms"])) / (float(_force["seconds"]) * 1000.0), 0.0, 1.0)
	_force_label.text = hood.t("FORCING THE LOCK   (walk off to stop)")
	_force_fill.size = Vector2(_force_back.size.x * done, _force_back.size.y)


## Somebody near, or we, at a case's lock: {node, drill}, every 2 s while it goes on.
func _on_noise(data: Variant) -> void:
	if not data is Dictionary:
		return
	var path := String((data as Dictionary).get("node", ""))
	var at: Node = get_node_or_null(NodePath(path)) if path.begins_with("/root/") else null
	if not at is ItemPickup or Sfx == null:
		return
	if not bool((data as Dictionary).get("drill", false)):
		Sfx.play_at(&"lockpick_start", at as Node3D, -4.0, randf_range(0.97, 1.03))
		return
	var until := Time.get_ticks_msec() + NOISE_GAP_MS
	if _drills.has(path) and is_instance_valid(_drills[path]["player"]):
		_drills[path]["until_ms"] = until
		return
	if not Sfx.master_enabled or not Sfx.has_sound(&"drill_working"):
		return
	var drill := AudioStreamPlayer3D.new()
	drill.stream = Sfx.stream(&"drill_working")
	drill.bus = &"Sfx"
	drill.volume_db = -4.0
	drill.unit_size = 5.0
	drill.max_distance = 30.0
	at.add_child(drill)
	drill.play()
	_drills[path] = {"player": drill, "until_ms": until}


# ------------------------------------------------------------------ case window

func _on_case_open(_w: Node) -> void:
	_draw_case()
	var player = hood.player()
	if player != null and player.get(&"inventory") != null and _watched == null:
		_watched = player.inventory
		_watched.changed.connect(_on_pockets)


func _on_case_close(_w: Node) -> void:
	if _watched != null and is_instance_valid(_watched) and _watched.changed.is_connected(_on_pockets):
		_watched.changed.disconnect(_on_pockets)
	_watched = null
	if bool(_case.get("ok", false)):
		net.request("cases", {"op": "close", "uid": String(_case.get("uid", ""))})
	_case = {}


## The pockets changed: draw again, but never under somebody's fingers while they type.
func _on_pockets() -> void:
	if (is_instance_valid(_code_field) and _code_field.has_focus()) \
			or (is_instance_valid(_gift_name) and _gift_name.has_focus()):
		return
	_draw_case()


func _draw_case() -> void:
	if not is_instance_valid(_case_box):
		return
	_clear(_case_box)
	if _case.is_empty():
		_case_box.add_child(hood.ui.text("Opening the case...", true))
		return
	if not bool(_case.get("ok", false)):
		_draw_refused()
		return
	var uid := String(_case.get("uid", ""))
	var rows: Array = _case.get("rows", [])
	_case_box.add_child(hood.ui.title(String(_case.get("label", "Case"))))
	var about: String = hood.t("%d of %d slots used") % [rows.size(), int(_case.get("max_rows", 0))]
	if bool(_case.get("forced", false)):
		about += ". " + hood.t("The lock was forced")
	if bool(_case.get("stolen", false)):
		about += ". " + hood.t("Reported stolen")
	_case_box.add_child(hood.ui.text(about, true))
	if String(_case.get("contract", "")) != "":
		_case_box.add_child(hood.ui.text(String(_case["contract"]), true))
	var flex := bool(_case.get("flex", false))
	var owner_me := bool(_case.get("owner_me", false))
	var flex_text := ""
	if flex and String(_case.get("shown_by", "")) != "":
		flex_text = hood.t("%s shows you what is inside.") % String(_case["shown_by"])
	elif flex and bool(_case.get("carried", false)):
		flex_text = hood.t("In your hands: set it down to take things out or put things in.")
	elif flex:
		flex_text = hood.t("You can look, not touch: only its owner and people they trust take things out.")
	if flex_text != "":
		_case_box.add_child(hood.ui.text(flex_text, true))
	if bool(_case.get("can_lock", owner_me)):
		_draw_lock(uid)
	if owner_me:
		_draw_owner(uid)
	elif flex and bool(_case.get("has_code", false)) and not bool(_case.get("can_lock", false)) \
			and not bool(_case.get("carried", false)):
		_draw_code_entry(String(_case.get("node", "")))
	if flex and bool(_case.get("can_force", false)) and not bool(_case.get("carried", false)):
		var node_f := String(_case.get("node", ""))
		_case_box.add_child(hood.ui.button("FORCE IT OPEN (%s)" % hood.t(String(_case.get("lock", "a lockpick"))),
			func() -> void:
				net.request("cases", {"op": "force", "node": node_f})
				hood.ui.close(CASE_WINDOW)))
	_case_box.add_child(hood.ui.rule())
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if rows.is_empty():
		list.add_child(hood.ui.text("The case is empty.", true))
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var at: int = int(row.get("row", -1))
		var count: int = int(row.get("count", 0))
		var text := "%s x%d" % [String(row.get("name", row.get("id", "?"))), count]
		if bool(row.get("missing", false)):
			list.add_child(_line(text + "  (" + hood.t("its mod is not installed") + ")", []))
			continue
		list.add_child(_line(text, [] if flex else [["TAKE", func() -> void:
			net.request("cases", {"op": "take", "uid": uid, "row": at, "count": count})]]))
	_draw_rigs(list, uid, flex)
	if flex:
		_case_box.add_child(list)
		return
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.text("Put in from your pockets", true))
	for slot: Dictionary in _pocket_items():
		var put_at: int = int(slot["slot"])
		var put_id := String(slot["id"])
		var put_count: int = int(slot["count"])
		list.add_child(_line("%s x%d" % [slot["name"], put_count], [["PUT", func() -> void:
			net.request("cases", {"op": "put", "uid": uid, "slot": put_at, "id": put_id, "count": put_count})]]))
	if owner_me:
		list.add_child(hood.ui.rule())
		var access: Array = _case.get("access", [])
		list.add_child(hood.ui.text("Opens it unlocked (Z on a person: GIVE CASE ACCESS)", true))
		if access.is_empty():
			list.add_child(hood.ui.text("Nobody yet.", true))
		for i in access.size():
			var who: int = i
			list.add_child(_line(String(access[i]), [["REMOVE", func() -> void:
				net.request("cases", {"op": "access", "give": false, "uid": uid, "who": who})]]))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	_case_box.add_child(scroll)


## LOCK / UNLOCK, for the owner and whoever knows the code.
func _draw_lock(uid: String) -> void:
	var locked := bool(_case.get("locked", false))
	var row := HBoxContainer.new()
	var has_code := bool(_case.get("has_code", false))
	var state: Label = hood.ui.text(("Locked: asks for the code." if has_code else "Locked.") if locked
		else "Unlocked: anyone can look inside.", true)
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(state)
	if locked or has_code:
		row.add_child(hood.ui.button("UNLOCK" if locked else "LOCK", func() -> void:
			net.request("cases", {"op": "lock", "uid": uid, "on": not locked})))
	_case_box.add_child(row)


## The owner's controls: SET CODE / CHANGE CODE, and GIVE AWAY by typed character name (Z on a person: GIVE YOUR CASE).
func _draw_owner(uid: String) -> void:
	_draw_set_code(uid, bool(_case.get("has_code", false)))
	var gift := HBoxContainer.new()
	_gift_name = LineEdit.new()
	_gift_name.placeholder_text = hood.t("Character name")
	_gift_name.max_length = 48
	_gift_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift.add_child(_gift_name)
	gift.add_child(hood.ui.button("GIVE AWAY", func() -> void:
		var who := _gift_name.text.strip_edges() if is_instance_valid(_gift_name) else ""
		if who != "":
			net.request("cases", {"op": "gift", "uid": uid, "name": who})))
	_case_box.add_child(gift)


## Four digits and one button: the owner's first code, or a new one.
func _draw_set_code(uid: String, has_code: bool) -> void:
	_code_row("New code" if has_code else "Pick a 4 digit code", "CHANGE CODE" if has_code else "SET CODE",
		func(code: String) -> void: net.request("cases", {"op": "set_code", "uid": uid, "code": code}))


## Four digits and OPEN: the code of a case that asks for it.
func _draw_code_entry(node: String) -> void:
	_code_row("Code", "OPEN", func(code: String) -> void:
		net.request("cases", {"op": "code", "node": node, "code": code}))


## A hidden field and its button (Enter presses it too). The digits leave the field the moment they are sent.
func _code_row(hint: String, word: String, send: Callable) -> LineEdit:
	var row := HBoxContainer.new()
	var field := LineEdit.new()
	field.placeholder_text = hood.t(hint)
	field.max_length = CODE_DIGITS
	field.secret = true
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := func() -> void:
		var code := field.text
		field.text = ""
		if code.length() == CODE_DIGITS and code.is_valid_int():
			send.call(code)
		else:
			hood.ui.toast(hood.t("A code is four digits."), 0)
	field.text_submitted.connect(func(_text: String) -> void: go.call())
	row.add_child(field)
	row.add_child(hood.ui.button(word, go))
	_case_box.add_child(row)
	_code_field = field
	return field


## J58: the packed machines (UNPACK) and what could be packed from here (PACK, or why not).
func _draw_rigs(list: VBoxContainer, uid: String, flex: bool) -> void:
	var rigs: Array = _case.get("rigs", [])
	var max_rigs: int = int(_case.get("max_rigs", 0))
	if rigs.is_empty() and (flex or max_rigs <= 0):
		return
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.text(hood.t("%d of %d machines packed") % [rigs.size(), max_rigs], true))
	for rig: Variant in rigs:
		if not rig is Dictionary:
			continue
		var pid := String(rig.get("pid", ""))
		list.add_child(_line(String(rig.get("name", rig.get("id", "?"))), [] if flex else [["UNPACK", func() -> void:
			net.request("cases", {"op": "unpack", "uid": uid, "pid": pid})]]))
	if flex:
		return
	var options: Array = _case.get("pack", [])
	if options.is_empty():
		list.add_child(hood.ui.text("Hold a machine or stand at a rack.", true))
	for o: Variant in options:
		if not o is Dictionary:
			continue
		var opt: Dictionary = o
		var where: String = String({"hands": "in your hands", "pocket": "in your pockets", "shelf": "on the rack"}.get(
			String(opt.get("from", "")), ""))
		var text := "%s (%s)" % [String(opt.get("name", "?")), hood.t(where)]
		var why := String(opt.get("why", ""))
		if why != "":
			list.add_child(_line(text + ": " + hood.t(why), []))
			continue
		var req := {"op": "pack", "uid": uid, "from": String(opt.get("from", "")), "rack": String(opt.get("rack", "")),
			"index": int(opt.get("index", -1)), "slot": int(opt.get("slot", -1))}
		list.add_child(_line(text, [["PACK", func() -> void: net.request("cases", req)]]))
	var node := String(_case.get("node", ""))
	if node != "":
		list.add_child(hood.ui.button("LOOK AGAIN", func() -> void:
			net.request("cases", {"op": "open", "node": node})))


func _draw_refused() -> void:
	_case_box.add_child(hood.ui.title("Case"))
	var why: Label = hood.ui.text(String(_case.get("reason", "")))
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_case_box.add_child(why)
	if bool(_case.get("ask_code", false)):
		_draw_code_entry(String(_case.get("node", "")))
		_code_field.grab_focus.call_deferred()
	if bool(_case.get("new_code", false)) and String(_case.get("uid", "")) != "":
		var mine := String(_case["uid"])
		_case_box.add_child(hood.ui.button("FORGOT IT: NEW CODE", func() -> void: _draw_forgot(mine)))
	var look: Variant = _case.get("lookup")
	if look is Dictionary:
		var l: Dictionary = look
		_case_box.add_child(hood.ui.rule())
		_case_box.add_child(hood.ui.text("Police lookup", true))
		_case_box.add_child(hood.ui.text(hood.t("%s, owned by %s") % [String(l.get("name", "")), String(l.get("owner", ""))]))
		if bool(l.get("stolen", false)):
			_case_box.add_child(hood.ui.text("Reported stolen"))
		if bool(l.get("forced", false)):
			_case_box.add_child(hood.ui.text("The lock was forced"))
		if String(l.get("contract", "")) != "":
			_case_box.add_child(hood.ui.text(String(l["contract"]), true))
	if bool(_case.get("can_force", false)):
		var node := String(_case.get("node", ""))
		_case_box.add_child(hood.ui.rule())
		_case_box.add_child(hood.ui.text(hood.t("Its lock takes %s. You have one. Forcing takes a while, and people hear it.")
			% String(_case.get("lock", "a lockpick")), true))
		_case_box.add_child(hood.ui.button("FORCE IT OPEN", func() -> void:
			net.request("cases", {"op": "force", "node": node})
			hood.ui.close(CASE_WINDOW)))


## The owner forgot the code: a new one in its place.
func _draw_forgot(uid: String) -> void:
	if not is_instance_valid(_case_box):
		return
	_clear(_case_box)
	_case_box.add_child(hood.ui.title("New code"))
	_draw_set_code(uid, true)
	_code_field.grab_focus.call_deferred()


## Pocket slots that could go in: [{slot, id, name, count}]. No cash, phone, bags, cases or unpaid goods (the server
## checks it all again).
func _pocket_items() -> Array:
	var out: Array = []
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return out
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Dictionary = slots[i]
		var id := String(row.get("id", ""))
		if row.is_empty() or id == "" or String(row.get("unpaid", "")) != "" or GameState.is_cash(StringName(id)) \
				or id == "hood_rp_phone" or id == "hood_rp_bag" or size_of_item(id) != "":
			continue
		var data: ItemData = ItemDB.get_item(StringName(id)) if ItemDB.has_item(StringName(id)) else null
		out.append({"slot": i, "id": id, "name": data.display_name if data != null else id,
			"count": int(row.get("count", 0))})
	return out


# ------------------------------------------------------------------ cargo cases list

func _rows_of(size: String) -> int:
	var rows: Variant = _list.get("rows", {})
	if rows is Dictionary and (rows as Dictionary).has(size):
		return int(rows[size])
	return int({"s": 12, "m": 24, "l": 40}.get(size, 0))


# ------------------------------------------------------------------ bank deliveries

## The contract's state in words, for the phone pages and the Services app.
## `moved`: the courier has the case on the move (courier_hire_state contracts[].moved).
func state_words(state: String, moved: bool, minutes: int) -> String:
	match state:
		"posted":
			return hood.t("waiting for a courier")
		"active":
			return hood.t("picked up, %d min left") % minutes if moved else hood.t("courier on the way, %d min left") % minutes
		"done":
			return hood.t("in the vault")
		"withdrawn":
			return hood.t("withdrawn")
		"expired":
			return hood.t("nobody took it")
		"returned":
			return hood.t("called off, case returned")
		"failed":
			return hood.t("failed, the case is lost")
	return state


# ------------------------------------------------------------------ helpers

func _is_open(window: StringName) -> bool:
	var w = UIManager.find_window(window)
	return w != null and w.is_open


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _line(text: String, buttons: Array) -> Control:
	var line := HBoxContainer.new()
	var label: Label = hood.ui.text(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(label)
	for b: Array in buttons:
		line.add_child(hood.ui.button(String(b[0]), b[1]))
	return line
