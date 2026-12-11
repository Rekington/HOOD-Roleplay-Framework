extends Node
## Cargo cases and courier hires on the client (features `cargo_cases`, `courier_hire`). By Rekington. All rights reserved (private test build, see LICENSE).
## Server side: hood_rp_server/modules/cases.gd and courier_hire.gd (message shapes there). Design: docs/cases.md.
## Shows and asks only: the server checks every request.
##
## - Registers the three case items (hood_rp_case_s / _m / _l) the same way the server does, so saved rows and
##   pickups of them are known here. Keep KINDS and FIELDS equal to the server's.
## - The O key (parts/binds.gd action hood_rp_case_open, rebindable in F3 > CONTROLS): the case you hold, the
##   case your look prompt is on, else the nearest case in front of you within REACH: cases {op: "open", node}.
## - Case window: the case's rows (TAKE), your pockets (PUT), who you trust (REMOVE), FORCE IT OPEN when the server
##   says a lockpick could open it, and an on-duty officer's lookup.
## - Your cases and the courier's hires are phone pages, drawn by views/jobs_levels.gd under the Courier job
##   (Jobs > Courier > My cases, Hires; 2026-12-10, they were game windows before). This file keeps their data and
##   asks the server: cases_state() / ask_list(), report_stolen / report_found / buy; hires_state() / ask_hires(),
##   offer(), contracts(role), answer_offer, hire_done, hire_cancel; the signal `changed` redraws the pages.
##   An offer to you opens the phone on Jobs > Courier > Hires (when nothing else is open) and toasts.
## - Hire window (customer side: Z on a courier > HIRE TO MOVE, views/interact.gd; the Services app may call
##   offer_hire too): a price and your map marker as the destination.
## - lines_for(target_id): [detail, extra] for the look prompt of a case ("Duffel bag, 3 of 12", "[O] Open case"),
##   for the prompt patch (hood_rp/patches/plates_prompt.gd once it asks this view too).
##
## For other views: Engine.get_meta(&"hood_rp_cases") is this node: open_cases() and open_hires(phone = null) open
## the phone pages, offer_hire(peer), give_access(peer), and the data calls above (the customer's own contracts are
## contracts("customer") with hire_done / hire_cancel, for the Services app).
##
## Game pieces used: ItemDB.has_item / get_item, ItemData.is_carry_only / is_placeable; hood.items.derive / create;
## hood.ui window / open / close / text / title / rule / button / toast; UIManager.local_player, find_window,
## gameplay_has_focus, is_chat_composing; Player.interaction.focused, Player.carry.holding, Player.inventory.slots;
## ItemPickup.item_id; MapWindow.has_marker / marker_position (ui/map_window.gd).

const META := &"hood_rp_cases"
const CASE_WINDOW := &"hood_rp_case"
const HIRE_WINDOW := &"hood_rp_hire"
const REACH := 3.0
const AIM_CONE := 0.7
const PRICE_STEPS := [50, 100, 250, 500, 1000]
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
var _offer := {}           # an offer to us (courier side)
var _hire_peer := 0        # the courier we are hiring
var _hire_price := 100
var _case_box: VBoxContainer
var _hire_box: VBoxContainer
var _watched: Object = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_register_items()
	hood.ui.window(CASE_WINDOW, "Case", func(b: VBoxContainer, _w: Node) -> void: _case_box = b,
		{"width": 540, "on_open": _on_case_open, "on_close": _on_case_close})
	hood.ui.window(HIRE_WINDOW, "Hire a courier", func(b: VBoxContainer, _w: Node) -> void: _hire_box = b,
		{"width": 440, "on_open": func(_w: Node) -> void: _draw_hire()})
	net.on("cases_state", _on_state)
	net.on("cases_result", _on_result)
	net.on("courier_hire_state", _on_hire_state)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_case = {}
			_offer = {}
			_list = {}
			_hires = {}
			for w: StringName in [CASE_WINDOW, HIRE_WINDOW]:
				hood.ui.close(w)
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


## The last courier_hire_state: {on, contracts: [{id, role, state, other, cases, price, at_dest, minutes_left}], offer}.
func hires_state() -> Dictionary:
	return _hires


func ask_hires() -> void:
	if net.active and net.feature_on("courier_hire"):
		net.request("courier_hire", {"op": "state"})


## The offer to us now (courier side): {id, face, cases, price, dest_area, seconds}, or {}.
func offer() -> Dictionary:
	return _offer


## Contracts where we are `role` ("courier" or "customer"; "" = all).
func contracts(role: String) -> Array:
	var out: Array = []
	var rows: Variant = _hires.get("contracts", [])
	if rows is Array:
		for c: Variant in rows:
			if not c is Dictionary:
				continue
			var mine := String((c as Dictionary).get("role", "")) == "customer"
			if role == "" or (role == "customer") == mine:
				out.append(c)
	return out


func answer_offer(id: String, yes: bool) -> void:
	_offer = {}
	net.request("courier_hire", {"op": "accept" if yes else "decline", "id": id})
	changed.emit()


func hire_done(id: String) -> void:
	net.request("courier_hire", {"op": "done", "id": id})


func hire_cancel(id: String) -> void:
	net.request("courier_hire", {"op": "cancel", "id": id})


func offer_hire(peer: int) -> void:
	_hire_peer = peer
	hood.ui.open(HIRE_WINDOW)


func give_access(peer: int) -> void:
	net.request("cases", {"op": "access", "give": true, "to": peer})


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
	var op := String((data as Dictionary).get("op", ""))
	if op == "hire" and bool((data as Dictionary).get("ok", false)) and _is_open(HIRE_WINDOW):
		hood.ui.close(HIRE_WINDOW)


func _on_hire_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var old_rows: Variant = _hires.get("contracts")
	_hires = (data as Dictionary).duplicate(true)
	if not _hires.has("contracts") and old_rows is Array:
		_hires["contracts"] = old_rows   # an offer comes alone ({on, offer}): keep the contracts we had
	var incoming: Variant = _hires.get("offer")
	if incoming is Dictionary and String((incoming as Dictionary).get("id", "")) != "":
		var fresh := String(_offer.get("id", "")) != String((incoming as Dictionary)["id"])
		_offer = (incoming as Dictionary).duplicate()
		var id := String(_offer["id"])
		if fresh:
			_offer_arrived()
			get_tree().create_timer(float(_offer.get("seconds", 30))).timeout.connect(func() -> void:
				if String(_offer.get("id", "")) == id:
					_offer = {}
					changed.emit())
	changed.emit()


## A hire offer to us: a toast, and the phone opens on Jobs > Courier > Hires when nothing else is open (as an
## incoming call opens it, views/calls.gd).
func _offer_arrived() -> void:
	hood.ui.toast(hood.t("%s wants to hire you to move %d case(s) for $%d. Answer on your phone: Jobs, Courier, Hires.")
		% [String(_offer.get("face", "Someone")), int(_offer.get("cases", 0)), int(_offer.get("price", 0))], 0)
	var phone = UIManager.find_window(&"phone")
	if phone != null and bool(phone.get(&"is_open")):
		return   # don't pull the phone away from what they are doing; the toast told them
	if not UIManager.gameplay_active or UIManager.has_blocking_window():
		return
	_open_page("hires")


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
		list.add_child(_line(text, [["TAKE", func() -> void:
			net.request("cases", {"op": "take", "uid": uid, "row": at, "count": count})]]))
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.text("Put in from your pockets", true))
	for slot: Dictionary in _pocket_items():
		var put_at: int = int(slot["slot"])
		var put_id := String(slot["id"])
		var put_count: int = int(slot["count"])
		list.add_child(_line("%s x%d" % [slot["name"], put_count], [["PUT", func() -> void:
			net.request("cases", {"op": "put", "uid": uid, "slot": put_at, "id": put_id, "count": put_count})]]))
	if bool(_case.get("owner_me", false)):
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
		_case_box.add_child(hood.ui.text("A lockpick could force it. It breaks the lockpick and the case stays marked.", true))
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


# ------------------------------------------------------------------ hiring a courier

func _draw_hire() -> void:
	if not is_instance_valid(_hire_box):
		return
	_clear(_hire_box)
	_hire_box.add_child(hood.ui.title("Hire to move"))
	var intro: Label = hood.ui.text("Your cases set down near you go to the marker on your map. The price is held from your cash until they arrive.", true)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(380, 0)
	_hire_box.add_child(intro)
	var marker := MapWindow.has_marker()
	_hire_box.add_child(hood.ui.text("Destination: your map marker" if marker else "Set a marker on your map first."))
	_hire_box.add_child(hood.ui.title("$%d" % _hire_price))
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	for step: int in PRICE_STEPS:
		var amount: int = step
		chips.add_child(hood.ui.button("$%d" % amount, func() -> void:
			_hire_price = amount
			_draw_hire()))
	_hire_box.add_child(chips)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("SEND OFFER", _send_hire))
	row.add_child(hood.ui.button("NOT NOW", func() -> void: hood.ui.close(HIRE_WINDOW)))
	_hire_box.add_child(row)


func _send_hire() -> void:
	if not MapWindow.has_marker():
		hood.ui.toast(hood.t("Set a marker on your map first."), 2)
		return
	var at: Vector3 = MapWindow.marker_position()
	net.request("courier_hire", {"op": "offer", "peer": _hire_peer, "price": _hire_price, "dest": [at.x, at.y, at.z]})


## The contract's state in words, for the phone pages and the Services app.
func state_words(state: String, at_dest: bool, minutes: int) -> String:
	match state:
		"offered":
			return hood.t("waiting for an answer")
		"active":
			return hood.t("at the destination") if at_dest else hood.t("on the way, %d min left") % minutes
		"done", "auto_done":
			return hood.t("delivered")
		"cancelled":
			return hood.t("cancelled")
		"expired":
			return hood.t("ran out of time")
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
