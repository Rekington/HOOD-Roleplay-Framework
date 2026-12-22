extends Node
## Business cards of gangs (front cards) and of players' shops (docs/front_cards.md). MIT License, Copyright (c) 2026 Rekington.
## Server: hood_rp_server modules/front_cards.gd (message shapes there), switch `gang_front_cards`. Shows and asks only.
##
## - The item `hood_rp_business_card`, always registered (also with the switch off), so kept cards stay in saves.
## - The card window: what the server says this player may read on it. LOOK AT CARD and TEAR UP CARD come from the item
##   menu (patches/kit_inventory_helpers.gd asks menu_entries). Tearing asks first, then takes a moment; closing the
##   window stops it.
## - Screens of the Contacts app, as views/gang_deals.gd: contacts.gd owns the page, the header and Back, and asks this
##   file for what is on them (MODES). Your Gang > Front cards: the front name, printing, the cards out. Home > Business
##   cards, only while you carry a working one: call, text, and for a boss the introduction.
## - The shop's page in Economy, Business management > Business cards: views/businesses.gd owns the page and Back, and asks
##   shop_part, fill_shop and shop_drills. Nothing a client is sent says whether a card in a pocket is a gang's or a
##   shop's, so nothing here may look different for one of them.
## - The INTERACT ring: SHOW BUSINESS CARD, while you carry one.
## Does nothing on a server that isn't ours, and nothing of it shows on a police phone.
##
## Game pieces used: ItemDB; UIManager.local_player, find_window, has_blocking_window; Inventory.slots; UITheme,
## UIFrameBox, JuicyButton. Engine.get_meta(&"hood_rp_front_cards").

const META := &"hood_rp_front_cards"
const CONTACTS := &"hood_rp_contacts"
const FEATURE := "gang_front_cards"
const GANGS := "gangs"
const SHOPS := "businesses"
const SHOPS_META := &"hood_rp_businesses"
const WINDOW := &"hood_rp_business_card"
const ITEM_ID := &"hood_rp_business_card"
## Equal to hood_rp_server modules/front_cards.gd ITEM_FIELDS.
const ITEM_FIELDS := {
	"display_name": "Business card",
	"description": "Somebody's business card.",
	"category": 5,              # ItemData.Category.VALUABLE
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.88, 0.86, 0.78),
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 1,             # ItemData.MeshKind.PLATE
	"mesh_size": Vector3(0.09, 0.01, 0.055),
}
## fronts (Your Gang > Front cards), front_name, front_print, front_list (the cards out), front_who (those naming one
## member), front_one; cards (the ones you carry), card.
const MODES := ["fronts", "front_name", "front_print", "front_list", "front_who", "front_one", "cards", "card"]
const LIST_MAX := 6        # more than this: by member first
const POCKET_EVERY := 1.0  # seconds between two looks at our own pockets, only with the phone's page open
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const GOOD := Color(0.36, 0.86, 0.46)
const WARN := Color(0.98, 0.80, 0.16)

var hood
var net: Node
var _Row: GDScript
# the phone
var _state := {}          # the last front_cards
var _who := ""            # front_who: the nickname
var _no := 0              # front_one: the serial number
var _card := ""           # card: its id
var _print_ends := 0      # ticks ms, 0 while nothing is printed
var _print_seconds := 1.0
var _print_shop := ""     # the shop it is printed for, "" for the gang
# the shop's page
var _shop_no := 0
var _shop_who := ""
var _shop_list: VBoxContainer
var _pocket_wait := 0.0
var _pocket_seen := ""
# the card window
var _box: VBoxContainer
var _shown := {}          # what is on the card
var _from := ""           # who shows it, "" for our own
var _slot := -1
var _ask_sure := false    # open the next card on the question
var _step := "look"       # look, sure, tearing
var _tear_ends := 0
var _tear_seconds := 1.0
var _bar: ColorRect


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Business card", _build, {"width": 420, "on_open": _on_window_open, "on_close": _on_window_close})
	net.on("front_cards", _on_state)
	net.on("front_cards_result", _on_result)
	net.on("front_card_seen", _on_seen)
	net.active_changed.connect(func(on: bool) -> void:
		_state = {}
		_print_ends = 0
		if not on:
			hood.ui.close(WINDOW))
	_add_to_ring.call_deferred()


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE) and (net.feature_on(GANGS) or net.feature_on(SHOPS))


func _add_to_ring() -> void:
	var ring := _meta(&"hood_rp_interact")
	if ring != null:
		ring.call(&"add", "show_business_card", {"label": "SHOW BUSINESS CARD", "who": "player", "order": 27, "feature": FEATURE,
			"show": func() -> bool: return is_on() and _my_card_slots() != "",
			"run": func(peer: int) -> void: net.request("front_cards", {"op": "show", "to": peer})})


func _process(delta: float) -> void:
	if _step == "tearing" and is_instance_valid(_bar):
		_fill_bar(_bar, _share(_tear_ends, _tear_seconds))
	if not is_on():
		return
	if _print_ends > 0:
		_move_print_bars()
	if not _page_open():
		return
	_pocket_wait -= delta
	if _pocket_wait <= 0.0:
		_pocket_wait = POCKET_EVERY
		var now := _my_card_slots()
		if now != _pocket_seen:
			_pocket_seen = now
			ask_state()


func _move_print_bars() -> void:
	var lists: Array = []
	if _print_shop != "":
		lists.append(_shop_list)
	elif _mode() == "front_print":
		for entry: Dictionary in _contacts().get(&"_pages"):
			lists.append(entry["list"])
	for list: Variant in lists:
		var fill: Node = (list as Node).find_child("BarFill", true, false) if is_instance_valid(list) else null
		if fill is ColorRect:
			_fill_bar(fill as ColorRect, _share(_print_ends, _print_seconds))


static func _fill_bar(bar: ColorRect, share: float) -> void:
	bar.anchor_right = share
	bar.offset_right = 0.0


static func _share(ends_ms: int, seconds: float) -> float:
	return clampf(1.0 - (ends_ms - Time.get_ticks_msec()) / (maxf(seconds, 0.1) * 1000.0), 0.0, 1.0)


## Which of our slots hold a card, as one text. Only to know when to ask: what is on them comes from the server.
func _my_card_slots() -> String:
	var me: Variant = UIManager.local_player
	if not me is Object or not is_instance_valid(me) or (me as Object).get(&"inventory") == null:
		return ""
	var out := ""
	var slots: Array = me.inventory.slots
	for i in slots.size():
		if slots[i] is Dictionary and String((slots[i] as Dictionary).get("id", "")) == String(ITEM_ID):
			out += "%d %s," % [i, (slots[i] as Dictionary).get("rp_card", "")]
	return out


# ------------------------------------------------------------------ messages

func ask_state() -> void:
	if is_on():
		net.request("front_cards", {"op": "state"})


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var shops_were: Variant = _state.get("shops", [])
	_state = data
	var job: Dictionary = _gang().get("job", {}) if _gang().get("job") is Dictionary else {}
	_print_shop = ""
	for part: Dictionary in _dicts(_state.get("shops", [])):
		if part.get("job") is Dictionary and not (part["job"] as Dictionary).is_empty():
			job = part["job"]
			_print_shop = String(part.get("shop", ""))
	_print_ends = 0
	if not job.is_empty():
		_print_seconds = float(job.get("seconds", 1.0))
		_print_ends = Time.get_ticks_msec() + int(float(job.get("left", 0.0)) * 1000.0)
	var mode := _mode()
	if mode in ["home", "gang"] or (MODES.has(mode) and mode != "front_name"):
		_contacts().call(&"_refresh")
	if _state.get("shops", []) != shops_were and _shop_view() != null:
		_shop_view().call(&"_draw")


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var ok := bool(d.get("ok", false))
	var reason := String(d.get("reason", ""))
	var op := String(d.get("op", ""))
	match op:
		"look":
			if ok and d.get("card") is Dictionary:
				_open_card(d["card"], "")
			else:
				hood.ui.toast(reason, 2)
			return
		"tear":
			if ok:
				_tear_seconds = float(d.get("seconds", 1.0))
				_tear_ends = Time.get_ticks_msec() + int(_tear_seconds * 1000.0)
				_set_step("tearing")
			else:
				_set_step("look")
				hood.ui.toast(reason, 2)
			return
		"tear_done":
			_step = "look"   # before the window closes: nothing is left to stop
			hood.ui.close(WINDOW)
			hood.ui.toast(reason, 1 if ok else 2)
			return
		"use":
			if ok:
				_go_on(String(d.get("how", "")), String(d.get("number", "")))
				return
		"show":
			hood.ui.toast(reason, 1 if ok else 2)
			return
	if reason != "":
		hood.ui.toast(reason, 1 if ok else 2)
	if op == "cancel" and ok and _shop_view() != null and String(_shop_view().get(&"_screen")) == "card_one":
		_shop_view().call(&"go", "card_list")
	if not _page_open() or not MODES.has(_mode()):
		return
	if op == "name" and ok:
		_contacts().call(&"_go", "fronts")
	elif op == "cancel" and ok:
		_contacts().call(&"_go", "front_list")
	_contacts().set(&"_status", reason)
	_contacts().call(&"_refresh", true)


func _on_seen(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("card") is Dictionary:
		return
	var from := String((data as Dictionary).get("from_name", ""))
	if from == "":
		from = hood.t("Someone")
	if UIManager.has_blocking_window() and not _window_open():
		hood.ui.toast(String(hood.t("%s tried to show you a business card.")) % from, 0)
		return
	hood.ui.toast(String(hood.t("%s shows you a business card.")) % from, 0)
	_open_card((data as Dictionary)["card"], from)


func _ask(data: Dictionary) -> void:
	var sent: bool = net.request("front_cards", data)
	_contacts().set(&"_status", hood.t("Asking around...") if sent else hood.t("Not connected to an RP server."))
	_contacts().call(&"_refresh", true)


# ------------------------------------------------------------------ the item menu and the card window

## patches/kit_inventory_helpers.gd: what a right click on the item in slot `index` gets on top, [[label, Callable]].
func menu_entries(index: int, id: StringName) -> Array:
	if String(id) != String(ITEM_ID) or not is_on():
		return []
	return [["Look at card", _look_at.bind(index, false)], ["Tear up card", _look_at.bind(index, true)]]


func _look_at(index: int, sure: bool) -> void:
	_slot = index
	_ask_sure = sure
	net.request("front_cards", {"op": "look", "slot": index})


func _open_card(card: Dictionary, from: String) -> void:
	if _step == "tearing":
		return
	_shown = card
	_from = from
	_step = "sure" if from == "" and _ask_sure else "look"
	_ask_sure = false
	if _window_open():
		_draw_card()
	else:
		hood.ui.open(WINDOW)


func _window_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_window_open(_w: Node) -> void:
	_draw_card()


func _on_window_close(_w: Node) -> void:
	if _step == "tearing":
		net.request("front_cards", {"op": "stop"})
	_step = "look"


func _set_step(step: String) -> void:
	_step = step
	_draw_card()


func _draw_card() -> void:
	if not is_instance_valid(_box):
		return
	_bar = null
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _from != "":
		_box.add_child(_label("By", String(hood.t("Shown to you by %s")) % _from, UITheme.FONT_MD, UITheme.TEXT_DIM))
	_box.add_child(_paper())
	match _step:
		"tearing":
			_box.add_child(_label("Ask", hood.t("Tearing it up..."), UITheme.FONT_MD, UITheme.TEXT, true))
			_box.add_child(_progress())
			_box.add_child(_buttons([["Stop", "STOP", _stop_tearing, false]]))
		"sure":
			_box.add_child(_label("Ask", hood.t("ARE YOU SURE?"), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
			_box.add_child(_label("Why", hood.t("The card is gone, and its contact with it."), UITheme.FONT_MD, UITheme.TEXT_DIM))
			_box.add_child(_buttons([["Tear", "TEAR IT UP", _tear, true], ["Keep", "KEEP IT", _set_step.bind("look"), false]]))
		_:
			if _from == "":
				_box.add_child(_buttons([["Show", "SHOW", _show_it, true], ["Tear", "TEAR UP", _set_step.bind("sure"), false]]))


## The card: the game's window frame, the business in the middle, who to ask for and the number under it, the serial
## number small in the corner. Only what the server sent is on it.
func _paper() -> Control:
	var frame := UIFrameBox.new()
	frame.top_color = UITheme.TITLE_BAR_TOP
	frame.bottom_color = UITheme.TITLE_BAR_BOTTOM
	frame.border_color = UITheme.BORDER_LIT
	frame.border_width = 1
	frame.bracket_color = UITheme.BRACKET
	frame.bracket_length = 10.0
	frame.bracket_width = 2.0
	frame.set_content_margin_all(18)
	var card := PanelContainer.new()
	card.name = "Card"
	card.add_theme_stylebox_override("panel", frame)
	card.custom_minimum_size = Vector2(0, 170)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var front := String(_shown.get("front", ""))
	if front == "":
		col.add_child(_label("Front", hood.t("The print has worn off."), UITheme.FONT_MD, UITheme.TEXT_DIM))
		return card
	var title := _label("Front", front, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	if _shown.has("nick"):
		col.add_child(_label("Nick", String(hood.t("Ask for %s")) % String(_shown["nick"]), UITheme.FONT_MD, UITheme.TEXT, true))
	if _shown.has("number"):
		col.add_child(_label("Number", String(_shown["number"]), UITheme.FONT_LG, UITheme.TEXT, true))
	if bool(_shown.get("dead", false)):
		col.add_child(_label("State", hood.t("Out of service"), UITheme.FONT_MD, UITheme.ERROR, true))
	if _shown.has("no"):
		var no := _label("No", "No. %03d" % int(_shown["no"]), UITheme.FONT_SM, UITheme.TEXT_MUTED)
		no.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		col.add_child(no)
	return card


func _progress() -> Control:
	var track := ColorRect.new()
	track.name = "Progress"
	track.color = UITheme.TITLE_BAR_LINE
	track.custom_minimum_size = Vector2(0, 6)
	_bar = ColorRect.new()
	_bar.color = UITheme.ACCENT_BRIGHT
	track.add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill_bar(_bar, 0.0)
	return track


func _label(node_name: String, text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.name = node_name
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A line of the game's own buttons: [[node name, text, press, primary]].
func _buttons(rows: Array) -> Control:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 12)
	for row: Array in rows:
		var b := JuicyButton.new()
		b.name = String(row[0])
		b.text = hood.t(String(row[1]))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(140, 32)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UITheme.font_title())
		b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
		if bool(row[3]):
			UITheme.apply_primary_button(b)
		else:
			UITheme.apply_text_button(b, UITheme.FONT_MD)
		b.add_theme_stylebox_override("focus", UITheme.empty())
		b.pressed.connect(row[2] as Callable)
		line.add_child(b)
	return line


func _show_it() -> void:
	net.request("front_cards", {"op": "show", "slot": _slot})
	hood.ui.close(WINDOW)


func _tear() -> void:
	net.request("front_cards", {"op": "tear", "slot": _slot})


func _stop_tearing() -> void:
	net.request("front_cards", {"op": "stop"})
	_set_step("look")


# ------------------------------------------------------------------ for contacts.gd

## The row this adds to the gang screen, for whoever may do something with it.
func gang_rows(contacts: Object, entry: Dictionary) -> void:
	if not is_on() or not (bool(_gang().get("can_name", false)) or bool(_gang().get("can_print", false))) or _seized(contacts):
		return
	var front := String(_gang().get("front", ""))
	contacts.call(&"_line", entry, hood.t("Front cards"), "" if front == "" else front, GOOD, open_fronts,
		hood.t("Rather stay quiet? Print front cards instead."))


## The other way, under the question of going public (contacts.gd ask_sure): {} while it isn't there.
func offer() -> Dictionary:
	if not is_on() or not bool(_gang().get("can_print", false)):
		return {}
	return {"text": hood.t("Rather stay quiet? Print front cards instead."), "press": open_fronts}


## The home screen's row: only while a working card is in our pockets.
func home_rows() -> Array:
	var rows := _carried()
	if rows.is_empty():
		return []
	return [{"id": "cards", "title": hood.t("Business cards"), "value": str(rows.size()), "colour": GOOD, "press": _open_cards}]


func has_mode(mode: String) -> bool:
	return MODES.has(mode)


func title(mode: String) -> String:
	match mode:
		"front_name":
			return hood.t("Front name")
		"front_print":
			return hood.t("Print a card")
		"front_list":
			return hood.t("Cards out")
		"front_who":
			return _who
		"front_one":
			return _no_text(_no)
		"cards":
			return hood.t("Business cards")
		"card":
			return String(_carried_row().get("front", ""))
	return hood.t("Front cards")


## The screen Back goes to.
func back(mode: String) -> String:
	match mode:
		"fronts":
			return "gang"
		"front_who":
			return "front_list"
		"front_one":
			return "front_who" if _drills(_cards_out()) else "front_list"
		"cards":
			return "home"
		"card":
			return "cards"
	return "fronts"


## The mode that can be shown instead of `mode`: one whose card, right or switch is gone falls back.
func settle(contacts: Object, mode: String) -> String:
	if mode == "cards" or mode == "card":
		if _carried().is_empty():
			return "home"
		return "cards" if mode == "card" and _carried_row().is_empty() else mode
	if not is_on() or _seized(contacts) or ((contacts.get(&"_gang") as Dictionary).get("gang", {}) as Dictionary).is_empty():
		return "gang"
	if mode in ["front_name", "front_list", "front_who", "front_one"] and not bool(_gang().get("can_name", false)):
		return "fronts"
	if mode == "front_print" and (not bool(_gang().get("can_print", false)) or String(_gang().get("front", "")) == ""):
		return "fronts"
	if mode == "front_one" and _cards_out().filter(func(r: Dictionary) -> bool: return int(r.get("no", 0)) == _no).is_empty():
		return "front_list"
	if mode == "front_who" and _cards_of(_cards_out(), _who).is_empty():
		return "front_list"
	return mode


func fill(contacts: Object, entry: Dictionary, mode: String) -> void:
	match mode:
		"fronts":
			_fill_fronts(contacts, entry)
		"front_name":
			_fill_name(contacts, entry)
		"front_print":
			_fill_print(contacts, entry)
		"front_list":
			_fill_list(contacts, entry)
		"front_who":
			_card_lines(contacts, entry, _cards_of(_cards_out(), _who))
		"front_one":
			_fill_one(contacts, entry)
		"cards":
			_fill_cards(entry)
		"card":
			_fill_card(contacts, entry)


# ------------------------------------------------------------------ Your Gang > Front cards

func open_fronts() -> void:
	_contacts().call(&"_go", "fronts")
	ask_state()


func _fill_fronts(contacts: Object, entry: Dictionary) -> void:
	var gang := _gang()
	if gang.is_empty():
		contacts.call(&"_note", entry, hood.t("Asking the server..."))
		return
	var front := String(gang.get("front", ""))
	var wait := int(gang.get("wait", 0))
	if bool(gang.get("can_name", false)) and wait <= 0:
		contacts.call(&"_line", entry, hood.t("Front name"), front if front != "" else String(hood.t("Choose")),
			GOOD if front != "" else WARN, _open_name)
	else:
		contacts.call(&"_line", entry, hood.t("Front name"), front if front != "" else String(hood.t("None")), GOOD, Callable(),
			String(hood.t("New one in %d h")) % ceili(wait / 3600.0) if wait > 0 else "")
	if front != "" and bool(gang.get("can_print", false)):
		contacts.call(&"_line", entry, hood.t("Print a card"), "$%d" % int(gang.get("price", 0)), WHITE, _go.bind("front_print"))
	var out: String = String(hood.t("%d of %d")) % [int(gang.get("live", 0)), int(gang.get("cap", 0))]
	if bool(gang.get("can_name", false)):
		contacts.call(&"_line", entry, hood.t("Cards out"), out, WHITE, _go.bind("front_list"))
	contacts.call(&"_note", entry, hood.t("Hand one to somebody like any item. They see this name, a nickname and the number. "
		+ "Police only see the name."))


func _open_name() -> void:
	_contacts().set(&"_draft", "")
	_go("front_name")


func _fill_name(contacts: Object, entry: Dictionary) -> void:
	contacts.call(&"_name_box", entry)
	contacts.call(&"_note", entry, hood.t("3 to 24 characters. Esc stops typing."))
	contacts.call(&"_act", entry, hood.t("Use this name"), func() -> void: send_name(String(contacts.get(&"_draft"))))
	(entry["list"] as VBoxContainer).add_child(_Row.head(hood.t("Or pick one")))
	for name: Variant in _gang().get("suggestions", []):
		contacts.call(&"_line", entry, String(name), "", WHITE, send_name.bind(String(name)))
	contacts.call(&"_show_name")


## A front name typed (contacts.gd, also on Enter) or picked: it stands for a day, so it asks first.
func send_name(raw: String) -> void:
	var name := raw.strip_edges()
	if name.length() < 3:
		_contacts().set(&"_status", hood.t("Type a name first: 3 to 24 characters."))
		_contacts().call(&"_refresh", true)
		return
	_contacts().call(&"ask_sure", hood.t("Front name"), [name, hood.t("It goes on every new card. You can't change it again today.")],
		_ask.bind({"op": "name", "name": name}))


func _fill_print(contacts: Object, entry: Dictionary) -> void:
	var gang := _gang()
	if _print_ends > 0 and _print_shop == "":
		(entry["list"] as VBoxContainer).add_child(_Row.row(hood.t("Printing a card"), "", WHITE, Callable(),
			hood.t("Stay where you are."), {"bar": _share(_print_ends, _print_seconds), "ink": GOOD}))
		contacts.call(&"_act", entry, hood.t("Stop"), _ask.bind({"op": "stop"}))
		return
	contacts.call(&"_line", entry, hood.t("Costs"), "$%d" % int(gang.get("price", 0)))
	contacts.call(&"_line", entry, hood.t("Cards out"), String(hood.t("%d of %d")) % [int(gang.get("live", 0)), int(gang.get("cap", 0))])
	contacts.call(&"_line", entry, hood.t("Printed today"),
		String(hood.t("%d of %d")) % [int(gang.get("today", 0)), int(gang.get("day_cap", 0))])
	if not bool(gang.get("can_pick", false)):
		contacts.call(&"_act", entry, hood.t("Print my card"), _ask.bind({"op": "print", "key": ""}))
		return
	(entry["list"] as VBoxContainer).add_child(_Row.head(hood.t("Who does it name?")))
	for row: Variant in (contacts.get(&"_gang") as Dictionary).get("members", []):
		if row is Dictionary and (bool((row as Dictionary).get("online", false)) or bool((row as Dictionary).get("me", false))):
			var me := bool((row as Dictionary).get("me", false))
			var nick := String((row as Dictionary).get("name", ""))
			contacts.call(&"_line", entry, String(hood.t("%s (you)")) % nick if me else nick, "", WHITE,
				_ask.bind({"op": "print", "key": "" if me else String((row as Dictionary).get("key", ""))}))
	contacts.call(&"_note", entry, hood.t("Only who is in the city: the card gets the number of their phone."))


func _fill_list(contacts: Object, entry: Dictionary) -> void:
	var rows := _cards_out()
	if rows.is_empty():
		contacts.call(&"_note", entry, hood.t("No cards out."))
	elif not _drills(rows):
		_card_lines(contacts, entry, rows)
	else:
		for nick: String in _names(rows):
			contacts.call(&"_line", entry, nick, str(_cards_of(rows, nick).size()), WHITE, _open_who.bind(nick))


func _card_lines(contacts: Object, entry: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		contacts.call(&"_line", entry, _no_text(int(row.get("no", 0))), _ago(int(row.get("ago", 0))), GREY,
			_open_one.bind(int(row.get("no", 0))), String(row.get("nick", "")))


func _fill_one(contacts: Object, entry: Dictionary) -> void:
	for row: Dictionary in _cards_out():
		if int(row.get("no", 0)) == _no:
			contacts.call(&"_line", entry, hood.t("Names"), String(row.get("nick", "")))
			contacts.call(&"_line", entry, hood.t("Printed"), _ago(int(row.get("ago", 0))), GREY)
	contacts.call(&"_danger", entry, hood.t("Cancel card"), func() -> void:
		contacts.call(&"ask_sure", hood.t("Cancel card"), [_no_text(_no), hood.t("Whoever carries it can't reach you with it any more.")],
			_ask.bind({"op": "cancel", "no": _no})))


func _open_who(nick: String) -> void:
	_who = nick
	_go("front_who")


func _open_one(no: int) -> void:
	_no = no
	_go("front_one")


# ------------------------------------------------------------------ a shop's page (views/businesses.gd)

## What the server says about this shop's cards, {} for somebody who may not print there.
func shop_part(shop: String) -> Dictionary:
	if is_on() and net.feature_on(SHOPS):
		for part: Dictionary in _dicts(_state.get("shops", [])):
			if String(part.get("shop", "")) == shop:
				return part
	return {}


func _shop_cards(shop: String) -> Array:
	return _dicts(shop_part(shop).get("cards", []))


## So many cards out that the list goes by name first.
func shop_drills(shop: String) -> bool:
	return _drills(_shop_cards(shop))


## Is the card, or the name, that this screen is about still on the list?
func shop_shows(shop: String, screen: String) -> bool:
	if screen == "card_who":
		return not _cards_of(_shop_cards(shop), _shop_who).is_empty()
	return _shop_cards(shop).any(func(r: Dictionary) -> bool: return int(r.get("no", 0)) == _shop_no)


## The screens cards, card_print, card_list, card_who, card_one and card_sure of `view` (views/businesses.gd).
func fill_shop(view: Object, list: VBoxContainer, screen: String, shop: String) -> void:
	_shop_list = list
	var part := shop_part(shop)
	match screen:
		"cards":
			list.add_child(_Row.row(hood.t("Print a card"), "$%d" % int(part.get("price", 0)), WHITE, _shop_go.bind("card_print")))
			var out: String = String(hood.t("%d of %d")) % [int(part.get("live", 0)), int(part.get("cap", 0))]
			list.add_child(_Row.row(hood.t("Cards out"), out, WHITE,
				_shop_go.bind("card_list") if bool(part.get("can_pick", false)) else Callable()))
			list.add_child(_Row.para(hood.t("Hand one to somebody like any item. It has the shop's name, a name and a number. "
				+ "Police only read the shop's name.")))
		"card_print":
			_fill_shop_print(view, list, shop, part)
		"card_list":
			var rows := _shop_cards(shop)
			if rows.is_empty():
				list.add_child(_Row.para(hood.t("No cards out.")))
			elif not _drills(rows):
				_shop_lines(view, list, rows)
			else:
				for nick: String in _names(rows):
					list.add_child(_Row.row(nick, str(_cards_of(rows, nick).size()), WHITE, func() -> void:
						_shop_who = nick
						view.call(&"go", "card_who")))
		"card_who":
			_shop_lines(view, list, _cards_of(_shop_cards(shop), _shop_who))
		"card_one":
			for row: Dictionary in _shop_cards(shop):
				if int(row.get("no", 0)) == _shop_no:
					list.add_child(_Row.row(_no_text(_shop_no), _ago(int(row.get("ago", 0))), GREY))
					list.add_child(_Row.row(hood.t("Names"), String(row.get("nick", ""))))
					list.add_child(_Row.action(hood.t("Cancel card"), _shop_go.bind("card_sure"), WARN))
		"card_sure":
			var yes := func() -> void:
				view.call(&"go", "card_one")
				net.request("front_cards", {"op": "cancel", "shop": shop, "no": _shop_no})
			_Row.question(list, {"ask": hood.t("ARE YOU SURE?"), "yes": hood.t("YES"), "no": hood.t("NO")},
				[_no_text(_shop_no), hood.t("Whoever carries it can't reach you with it any more.")], yes, _shop_go.bind("card_one"))


func _fill_shop_print(view: Object, list: VBoxContainer, shop: String, part: Dictionary) -> void:
	if _print_ends > 0 and _print_shop == shop:
		list.add_child(_Row.row(hood.t("Printing a card"), "", WHITE, Callable(), hood.t("Stay where you are."),
			{"bar": _share(_print_ends, _print_seconds), "ink": GOOD}))
		list.add_child(_Row.action(hood.t("Stop"), _shop_ask.bind({"op": "stop"})))
		return
	list.add_child(_Row.row(hood.t("Costs"), "$%d" % int(part.get("price", 0))))
	list.add_child(_Row.row(hood.t("Cards out"), String(hood.t("%d of %d")) % [int(part.get("live", 0)), int(part.get("cap", 0))]))
	list.add_child(_Row.row(hood.t("Printed today"), String(hood.t("%d of %d")) % [int(part.get("today", 0)), int(part.get("day_cap", 0))]))
	list.add_child(_Row.action(hood.t("Print my card"), _shop_ask.bind({"op": "print", "shop": shop})))
	var staff := _dicts((view.call(&"_detail") as Dictionary).get("staff", []))
	if bool(part.get("can_pick", false)) and not staff.is_empty():
		list.add_child(_Row.head(hood.t("Or for somebody here")))
		for row: Dictionary in staff:
			list.add_child(_Row.row(String(row.get("name", "")), "", WHITE,
				_shop_ask.bind({"op": "print", "shop": shop, "who": int(row.get("n", 0))})))
	list.add_child(_Row.para(hood.t("Your full name and your phone's number go on it.")))


func _shop_lines(view: Object, list: VBoxContainer, rows: Array) -> void:
	for row: Dictionary in rows:
		var no := int(row.get("no", 0))
		var press := func() -> void:
			_shop_no = no
			view.call(&"go", "card_one")
		list.add_child(_Row.row(_no_text(no), _ago(int(row.get("ago", 0))), GREY, press, String(row.get("nick", ""))))


func _shop_ask(data: Dictionary) -> void:
	if not net.request("front_cards", data):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


func _shop_go(screen: String) -> void:
	_shop_view().call(&"go", screen)


func _shop_view() -> Object:
	return _meta(SHOPS_META)


# ------------------------------------------------------------------ Home > Business cards

func _open_cards() -> void:
	_go("cards")
	ask_state()


func _fill_cards(entry: Dictionary) -> void:
	for row: Dictionary in _carried():
		(entry["list"] as VBoxContainer).add_child(_Row.row(String(row.get("front", "")), "", WHITE,
			_open_one_card.bind(String(row.get("card", ""))), String(hood.t("Ask for %s")) % String(row.get("nick", "")),
			{"glyph": "card", "ink": GOOD}))


func _open_one_card(ref: String) -> void:
	_card = ref
	_go("card")


## What a public gang's file offers, for whoever is on this card. A shop's card offers the same, the introduction too (the
## server answers it the same way): a row less would say which cards are a gang's.
func _fill_card(contacts: Object, entry: Dictionary) -> void:
	var row := _carried_row()
	var number := String(row.get("number", ""))
	contacts.call(&"_line", entry, hood.t("Ask for"), String(row.get("nick", "")))
	contacts.call(&"_line", entry, hood.t("Number"), number)
	contacts.call(&"_line", entry, hood.t("Card"), _no_text(int(row.get("no", 0))), GREY)
	var both: Array = []
	if contacts.call(&"_calls") != null:
		both.append({"id": "Call", "title": hood.t("Call"), "press": _use.bind("call")})
	if contacts.call(&"_texts") != null:
		both.append({"id": "Text", "title": hood.t("Text"), "press": _use.bind("text")})
	if not both.is_empty():
		(entry["list"] as VBoxContainer).add_child(_Row.grid(both, {"columns": 2}))
	var deals := _meta(&"hood_rp_gang_deals")
	if deals != null:
		deals.call(&"number_rows", contacts, entry, number, _card)
	if contacts.call(&"_texts") != null:
		contacts.call(&"_act", entry, hood.t("Save as a friend"), func() -> void:
			contacts.set(&"_file", {"with": number, "name": String(row.get("front", "")), "saved": false, "gang": true})
			contacts.set(&"_file_from", "cards")
			contacts.call(&"_open_friend_add", number))


## The server looks in our pockets first; its answer (_go_on) makes the call or opens the texts.
func _use(how: String) -> void:
	_ask({"op": "use", "card": _card, "how": how})


func _go_on(how: String, number: String) -> void:
	var contacts := _contacts()
	if contacts == null or number == "":
		return
	contacts.set(&"_status", "")
	contacts.call(&"_refresh", true)
	if how == "call":
		contacts.call(&"_call_number", number)
		return
	var texts: Variant = contacts.call(&"_texts")
	if texts is Object and (texts as Object).has_method(&"open_thread"):
		contacts.call(&"_came_from", true)
		(texts as Object).call(&"open_thread", contacts.call(&"_phone_of_pages"), number)


# ------------------------------------------------------------------ helpers

func _go(mode: String) -> void:
	_contacts().call(&"_go", mode)


func _gang() -> Dictionary:
	var gang: Variant = _state.get("gang", {})
	return gang if gang is Dictionary else {}


static func _dicts(rows: Variant) -> Array:
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


## The working cards we carry, as the server last sent them.
func _carried() -> Array:
	return _dicts(_state.get("cards", [])) if is_on() else []


func _carried_row() -> Dictionary:
	for row: Dictionary in _carried():
		if String(row.get("card", "")) == _card:
			return row
	return {}


func _cards_out() -> Array:
	return _dicts(_gang().get("cards", []))


func _cards_of(rows: Array, nick: String) -> Array:
	return rows.filter(func(r: Dictionary) -> bool: return String(r.get("nick", "")) == nick)


func _names(rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		if not out.has(String(row.get("nick", ""))):
			out.append(String(row.get("nick", "")))
	return out


func _drills(rows: Array) -> bool:
	return rows.size() > LIST_MAX and _names(rows).size() > 1


func _no_text(no: int) -> String:
	return "No. %03d" % no


func _ago(seconds: int) -> String:
	if seconds < 3600:
		return String(hood.t("%d min ago")) % (seconds / 60)
	return String(hood.t("%d h ago")) % (seconds / 3600) if seconds < 86400 else String(hood.t("%d d ago")) % (seconds / 86400)


func _seized(contacts: Object) -> bool:
	return bool((contacts.get(&"_gang") as Dictionary).get("seized", false))


func _mode() -> String:
	return String(_contacts().get(&"_mode")) if _contacts() != null else ""


func _page_open() -> bool:
	return _contacts() != null and bool(_contacts().call(&"_page_visible"))


func _contacts() -> Object:
	return _meta(CONTACTS)


func _meta(key: StringName) -> Object:
	var found: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return found as Object if found is Object and is_instance_valid(found) else null
