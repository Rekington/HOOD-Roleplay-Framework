extends Node
## Cargo cases and courier hires on the client (features `cargo_cases`, `courier_hire`). By Rekington. All rights reserved (private test build, see LICENSE).
## Server side: hood_rp_server/modules/cases.gd and courier_hire.gd (message shapes there). Design: docs/cases.md.
## Shows and asks only: the server checks every request.
##
## - Registers the three case items (hood_rp_case_s / _m / _l) the same way the server does, so saved rows and
##   pickups of them are known here. Keep KINDS and FIELDS equal to the server's.
## - The O key (parts/binds.gd action hood_rp_case_open, rebindable in F5 > CONTROLS): the case you hold, the
##   case your look prompt is on, else the nearest case in front of you within REACH: cases {op: "open", node}.
## - Case window: the case's rows (TAKE), your pockets (PUT), who you trust (REMOVE), FORCE IT OPEN when the server
##   says your tool fits its lock (J22 tiers: lockpick, advanced lockpick, drill), and an on-duty officer's lookup.
##   Flex (J22): O on the case in your own hands shows it read only (cases_state flex: true); set it down to move things.
## - J22 follow-up: whoever carries a case flexes it, and the server shows it to the people near them too (shown_by),
##   unless the owner locked it. An unlocked case of someone else's opens read only (FORCE IT OPEN when your tool
##   fits). The owner's controls: LOCK / UNLOCK and GIVE AWAY by character name. Z on a person: GIVE YOUR CASE, and
##   for an officer DEMAND CASE UNLOCK (gift_to, demand_unlock). The small Case window ASK_WINDOW answers a gift
##   (ACCEPT / DECLINE) or an officer's demand (UNLOCK IT / REFUSE): cases_gift, cases_demand.
## - J58 packed rigs: the window lists the packed machines (UNPACK) and what the server says you could pack from where
##   you stand (PACK: the prop in your hands, a rack in your pockets, a printer or miner on a rack shelf in reach, or
##   why not). LOOK AGAIN asks for the case again after you pick something up or walk to the rack.
## - Your cases and the courier's hires are phone pages, drawn by views/jobs_levels.gd under the Courier job
##   (Jobs > Courier > My cases, Hires; 2026-12-10, they were game windows before). This file keeps their data and
##   asks the server: cases_state() / ask_list(), report_stolen / report_found / buy (at a hardware store);
##   hires_state() / ask_hires(), jobs(), contracts(role), lost(), deliver(uid), withdraw(id), take_job(id),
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
const FIELDS := {
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"carry_only": true,
}
const SIZE_ORDER := ["s", "m", "l"]

var hood
var net: Node
## The case list, the hires or the offer changed (the phone pages in views/jobs_levels.gd redraw).
signal changed

var _case := {}            # the last cases_state {view: "case"}
var _list := {}            # the last cases_state {view: "list"}
var _hires := {}           # the last courier_hire_state
var _case_box: VBoxContainer
var _watched: Object = null
var _ask := {}             # the last cases_gift (kind "gift") or cases_demand (kind "demand")
var _ask_box: VBoxContainer
var _gift_name: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_register_items()
	hood.ui.window(CASE_WINDOW, "Case", func(b: VBoxContainer, _w: Node) -> void: _case_box = b,
		{"width": 540, "on_open": _on_case_open, "on_close": _on_case_close})
	net.on("cases_state", _on_state)
	net.on("cases_result", _on_result)
	net.on("courier_hire_state", _on_hire_state)
	hood.ui.window(ASK_WINDOW, "Case", func(b: VBoxContainer, _w: Node) -> void: _ask_box = b,
		{"width": 420, "on_open": func(_w: Node) -> void: _draw_ask()})
	net.on("cases_gift", func(data: Variant) -> void: _on_ask(data, "gift"))
	net.on("cases_demand", func(data: Variant) -> void: _on_ask(data, "demand"))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_case = {}
			_list = {}
			_hires = {}
			hood.ui.close(CASE_WINDOW)
			hood.ui.close(ASK_WINDOW)
			changed.emit())


func _exit_tree() -> void:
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


func buy(size: String) -> void:
	net.request("cases", {"op": "buy", "size": size})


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


## Book one of our cases for delivery to our bank (the server sets and takes the fee).
func deliver(uid: String) -> void:
	net.request("courier_hire", {"op": "post", "uid": uid})


func withdraw(id: String) -> void:
	net.request("courier_hire", {"op": "withdraw", "id": id})


func take_job(id: String) -> void:
	net.request("courier_hire", {"op": "accept", "id": id})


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
	return [detail, "[%s]  %s" % [_key_text(), hood.t("Open case")]]


# ------------------------------------------------------------------ the O key

func _unhandled_input(event: InputEvent) -> void:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null or not bool(binds.pressed(event, "case_open")):
		return
	if not net.active or not net.feature_on("cargo_cases"):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	var pickup := _case_in_reach()
	if pickup == null:
		return
	get_viewport().set_input_as_handled()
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
	var cam := get_viewport().get_camera_3d()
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


## Every line also arrives as a toast from the server; this only refreshes screens.
func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	if String((data as Dictionary).get("op", "")) == "hire":
		ask_hires()


func _on_hire_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_hires = (data as Dictionary).duplicate(true)   # a new job is announced by the server's own alert
	changed.emit()


# ------------------------------------------------------------------ case window

func _on_case_open(_w: Node) -> void:
	_draw_case()
	var player = hood.player()
	if player != null and player.get(&"inventory") != null and _watched == null:
		_watched = player.inventory
		_watched.changed.connect(_draw_case)


func _on_case_close(_w: Node) -> void:
	if _watched != null and is_instance_valid(_watched) and _watched.changed.is_connected(_draw_case):
		_watched.changed.disconnect(_draw_case)
	_watched = null
	if bool(_case.get("ok", false)):
		net.request("cases", {"op": "close", "uid": String(_case.get("uid", ""))})
	_case = {}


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
	if owner_me:
		_draw_owner(uid)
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
		list.add_child(hood.ui.text("Who else can open it (Z on a person: GIVE CASE ACCESS)", true))
		if access.is_empty():
			list.add_child(hood.ui.text("Only you.", true))
		for i in access.size():
			var who: int = i
			list.add_child(_line(String(access[i]), [["REMOVE", func() -> void:
				net.request("cases", {"op": "access", "give": false, "uid": uid, "who": who})]]))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	_case_box.add_child(scroll)


## The owner's controls: LOCK / UNLOCK, and GIVE AWAY by typed character name (Z on a person: GIVE YOUR CASE).
func _draw_owner(uid: String) -> void:
	var locked := bool(_case.get("locked", false))
	var row := HBoxContainer.new()
	var state: Label = hood.ui.text("Locked: only you open it or see inside." if locked
		else "Unlocked: anyone can look inside.", true)
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(state)
	row.add_child(hood.ui.button("UNLOCK" if locked else "LOCK", func() -> void:
		net.request("cases", {"op": "lock", "uid": uid, "on": not locked})))
	_case_box.add_child(row)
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


## J58: the packed machines (UNPACK) and what could be packed from here (PACK, or why not).
func _draw_rigs(list: VBoxContainer, uid: String, flex: bool) -> void:
	var rigs: Array = _case.get("rigs", [])
	var max_rigs: int = int(_case.get("max_rigs", 0))
	if rigs.is_empty() and (flex or max_rigs <= 0):
		return
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.text(hood.t("Packed rig: %d of %d machines") % [rigs.size(), max_rigs], true))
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
		list.add_child(hood.ui.text("Hold a printer, miner or rack, or stand at your rack, to pack it.", true))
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
		_case_box.add_child(hood.ui.text(hood.t("Its lock takes %s. You have one: force it, and the case stays marked.")
			% String(_case.get("lock", "a lockpick")), true))
		_case_box.add_child(hood.ui.button("FORCE IT OPEN", func() -> void:
			net.request("cases", {"op": "force", "node": node})
			hood.ui.close(CASE_WINDOW)))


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
