extends Node
## Gang headquarters and the heists that take them (J31, docs/gang_heists.md). MIT, by Rekington. Server:
## modules/gang_heists.gd, switch `gang_heists`; with it off, or on another server, nothing of this shows.
##
## - At a headquarters building a gang member gets GANG HQ in the quick menu (Z): the window says who holds it, and has
##   START THE HEIST, DECLARE WAR (the boss), the door lock and the gang stash of their own building.
## - During a heist both gangs see the clock on their screen, and the building on the compass and the map.
## - On the phone: Your Gang, Headquarters (modes hqs, hq_site, hq_lease). The page belongs to views/contacts.gd;
##   views/gang_deals.gd hands these modes on to this file.
## Shows and asks only: the server decides, and it tells only gang members who holds what.
##
## Requests: `gang_hq` {op, site, lease, sure, locked, slot, id, count, index, amount}. Replies: `gang_hq_state`,
## `gang_hq_stash`, `gang_hq_result` {ok, op, reason}, `gang_heist` (the running heist, {} when it is over).
##
## Game and loader pieces used, as views/stash_window.gd: hood.ui.window, res://scenes/ui/inventory_slot.tscn (show_item,
## clicked, count_label), Player.inventory.slots, UIManager.find_window; CompassCatalog.register for the two pins.

const META := &"hood_rp_gang_heists"
const CONTACTS := &"hood_rp_contacts"
const FEATURE := "gang_heists"
const WINDOW := &"hood_rp_gang_hq"
const SLICE := "gang_hq"
const MODES := ["hqs", "hq_site", "hq_lease"]
const SLOT_SCENE := "res://scenes/ui/inventory_slot.tscn"
const COLUMNS := 6
const CASH_STEPS := [100, 1000, 0]   # 0: all of it
const RUN_STALE_MS := 6000           # no word from the server for this long: the clock goes
const PIN_HQ := &"hood_rp_gang_hq"
const PIN_HEIST := &"hood_rp_gang_heist"
const PINS_EVERY := 2.0
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const GOOD := Color(0.36, 0.86, 0.46)
const WARN := Color(0.98, 0.80, 0.16)
const BAD := Color(0.86, 0.33, 0.30)

var hood
var net: Node
var _Row: GDScript
var _scene: PackedScene
var _state := {}          # the last gang_hq_state
var _stash := {}          # the last gang_hq_stash while it is open
var _run := {}            # the last gang_heist
var _run_ms := 0
var _site := ""           # hq_site: the building on the phone
var _sure := ""           # window: the button that waits for a second press
var _said := ""           # window: the last answer
var _preview := false     # tester: made-up data, nothing is sent
var _box: VBoxContainer
var _watched: Object = null
var _hud: Control
var _hud_label: Label
var _hud_sub: Label
var _hud_fill: ColorRect
var _pins := {}           # pin id -> Node3D
var _pins_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	_scene = load(SLOT_SCENE) as PackedScene
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Headquarters", _build, {"width": 540, "on_open": _on_open, "on_close": _on_close})
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on("gang_hq_state", _on_state)
	net.on("gang_hq_stash", _on_stash)
	net.on("gang_hq_result", _on_result)
	net.on("gang_heist", _on_run)
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_active(_now: bool) -> void:
	_state = {}
	_run = {}
	_shut()


func _add_slice() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and is_instance_valid(menu) and (menu as Object).has_method(&"add_slice"):
		(menu as Object).call(&"add_slice", SLICE, {"label": "GANG HQ", "key": "", "order": 18, "feature": FEATURE,
			"illegal": true, "show": is_near, "run": open_window})


func _on() -> bool:
	return net != null and bool(net.active) and bool(net.feature_on(FEATURE))


## Is the player at a headquarters building now, as the server last said? The slice shows only then.
func is_near() -> bool:
	return _on() and _near() != ""


func _near() -> String:
	return String(_state.get("near", "")) if bool(_state.get("ok", false)) else ""


# ------------------------------------------------------------------ messages

func _on_state(data: Variant) -> void:
	if data is Dictionary and not _preview:
		take_state(data)


func take_state(data: Dictionary) -> void:
	_state = data
	if _is_open() and _near() == "":
		_shut()
	_refresh()
	_redraw_phone()


func _on_stash(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	_stash = data if bool((data as Dictionary).get("open", false)) else {}
	_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	var reason := String((data as Dictionary).get("reason", ""))
	_said = reason
	_sure = ""
	if reason != "":
		hood.ui.toast(reason, 1 if ok else 2)
	_refresh()
	var contacts := _contacts()
	if contacts != null and MODES.has(String(contacts.get(&"_mode"))):
		contacts.set(&"_confirm", "")
		contacts.set(&"_status", reason)
		contacts.call(&"_refresh")


func _on_run(data: Variant) -> void:
	if data is Dictionary and not _preview:
		take_run(data)


func take_run(data: Dictionary) -> void:
	var began: bool = _run.is_empty() != data.is_empty() or String(_run.get("phase", "")) != String(data.get("phase", ""))
	_run = data
	_run_ms = Time.get_ticks_msec()
	_draw_hud()
	if began:
		_pins_in = 0.0
		_refresh()


func _ask(data: Dictionary) -> void:
	if _preview:
		return
	if not bool(net.request("gang_hq", data)):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


# ------------------------------------------------------------------ the window

func open_window() -> void:
	if not _preview:
		_ask({"op": "state"})
	hood.ui.open(WINDOW)


func _shut() -> void:
	if _is_open():
		hood.ui.close(WINDOW)


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_sure = ""
	_said = ""
	var player = hood.player()
	if player != null and player.get(&"inventory") != null and _watched == null:
		_watched = player.inventory
		_watched.changed.connect(_pockets_changed)
	_refresh()


func _on_close(_w: Node) -> void:
	if not _stash.is_empty():
		_ask({"op": "close"})
	_stash = {}
	if _watched != null and is_instance_valid(_watched) and _watched.changed.is_connected(_pockets_changed):
		_watched.changed.disconnect(_pockets_changed)
	_watched = null


func _pockets_changed() -> void:
	if not _stash.is_empty():
		_refresh()


func _refresh() -> void:
	if not is_instance_valid(_box) or not _is_open():
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var row := _site_row(_near())
	if row.is_empty():
		_box.add_child(_text(hood.t("Nothing here for you.")))
		return
	_box.add_child(hood.ui.title(String(row.get("name", ""))))
	_box.add_child(_text(held_text(row)))
	var ours: bool = String(row.get("held", "")) == "ours"
	if bool(row.get("busy", false)):
		_box.add_child(_text(hood.t("A heist is on here now.")))
	if ours:
		_draw_ours()
	elif not bool(row.get("busy", false)):
		_draw_theirs(row)
	if _said != "":
		_box.add_child(_text(_said))


## Who has it, in a sentence.
func held_text(row: Dictionary) -> String:
	var safe := int(row.get("safe_left", 0))
	var text := ""
	match String(row.get("held", "")):
		"ours":
			text = hood.t("Your gang's headquarters.")
		"theirs":
			text = String(hood.t("Held by %s.")) % String(row.get("gang", ""))
		_:
			text = hood.t("The Harbour Boys hold it.")
	if safe > 0:
		text += " " + String(hood.t("No heist here for %s.")) % _left(safe)
	return text


func _draw_theirs(row: Dictionary) -> void:
	var rules: Dictionary = _state.get("rules", {})
	var site := String(row.get("id", ""))
	_box.add_child(_text(String(hood.t("Come with %d or more. The doors open after %s, then hold the ground floor for %s. Nobody "
		+ "of theirs may stand in it.")) % [int(rules.get("crew", 2)), _left(int(rules.get("warn", 60))),
		_left(int(rules.get("hold", 300)))]))
	var rest := int(_state.get("rest_left", 0))
	if rest > 0:
		_box.add_child(_text(String(hood.t("Your gang lies low for %s.")) % _left(rest)))
	if String(row.get("held", "")) == "theirs" and not bool(row.get("war", false)):
		if bool(_state.get("lead", false)):
			_box.add_child(_text(hood.t("War first. It starts at once, and peace needs both of you.")))
			_box.add_child(_sure_button("war", hood.t("DECLARE WAR"), {"op": "war", "site": site, "sure": true}))
		else:
			_box.add_child(_text(hood.t("Your boss has to declare war first.")))
	elif int(row.get("safe_left", 0)) <= 0 and rest <= 0:
		_box.add_child(_sure_button("start", hood.t("START THE HEIST"), {"op": "start", "site": site}))


func _draw_ours() -> void:
	var mine: Dictionary = _state.get("mine", {})
	var locked := bool(mine.get("locked", true))
	_box.add_child(hood.ui.button(hood.t("UNLOCK THE DOORS") if locked else hood.t("LOCK THE DOORS"),
		_ask.bind({"op": "lock", "locked": not locked})))
	if _stash.is_empty():
		_box.add_child(hood.ui.button(hood.t("OPEN THE STASH"), _ask.bind({"op": "stash"})))
		_box.add_child(_text(hood.t("The stash is in the middle of the ground floor. Lose the building and it goes with it.")))
		return
	var rows: Array = []
	for row: Variant in _stash.get("rows", []):
		if row is Dictionary:
			rows.append(row)
	var slots := int(_stash.get("slots", 30))
	var cash := int(_stash.get("cash", 0))
	_box.add_child(hood.ui.rule())
	_box.add_child(_text(String(hood.t("Gang stash. %d of %d slots. Cash: %s.")) % [rows.size(), slots, _money(cash)]))
	var take := bool(_stash.get("take", true))
	if take:
		_box.add_child(_cash_line(hood.t("Take"), cash, func(n: int) -> void: _ask({"op": "cash", "amount": n})))
	var held := _cash_slot()
	_box.add_child(_cash_line(hood.t("Put in"), int(held.get("count", 0)), func(n: int) -> void:
		_ask({"op": "put", "slot": held["slot"], "id": held["id"], "count": n})))
	var grid := _grid()
	for i in maxi(slots, ceili(rows.size() / float(COLUMNS)) * COLUMNS):
		var row: Dictionary = rows[i] if i < rows.size() else {}
		_add_slot(grid, row, func() -> void:
			if take:
				_ask({"op": "take", "index": row["index"], "id": row["id"], "count": row["count"]}))
	_box.add_child(_scroll(grid, 190))
	_box.add_child(_text(hood.t("Your pockets. Click to put in, click above to take.") if take
		else hood.t("Your pockets. Click to put in. Your rank can't take out.")))
	var pockets := _grid()
	for row: Dictionary in _pocket_rows():
		_add_slot(pockets, row, func() -> void:
			_ask({"op": "put", "slot": row["slot"], "id": row["id"], "count": 0}))
	_box.add_child(_scroll(pockets, 130))


## A button that says what it is about to do and waits for a second press.
func _sure_button(id: String, label: String, request: Dictionary) -> Button:
	return hood.ui.button(String(hood.t("SURE? %s")) % label if _sure == id else label, func() -> void:
		if _sure == id:
			_sure = ""
			_ask(request)
		else:
			_sure = id
		_refresh())


func _cash_line(title: String, have: int, press: Callable) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var label := _text(title)
	label.custom_minimum_size = Vector2(70, 0)
	line.add_child(label)
	for step: int in CASH_STEPS:
		var btn: Button = hood.ui.button(_money(step) if step > 0 else hood.t("ALL"), func() -> void:
			press.call(step if step > 0 else have))
		btn.disabled = have <= 0 or have < step
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(btn)
	return line


func _text(text: String) -> Label:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


func _scroll(grid: GridContainer, height: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(grid)
	scroll.add_child(center)
	return scroll


func _add_slot(grid: Container, row: Dictionary, press: Callable) -> void:
	var slot := _scene.instantiate() as InventorySlot if _scene != null else null
	if slot == null:
		return
	slot.interactive = true
	slot.show_hotkey = false
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slot)
	var fill := func() -> void: _fill_slot(slot, row)
	if slot.is_node_ready():
		fill.call()
	else:
		slot.ready.connect(fill, CONNECT_ONE_SHOT)
	if row.is_empty():
		return
	slot.tooltip_text = "%s x%d" % [String(row.get("name", "")), int(row.get("count", 0))]
	if not bool(row.get("missing", false)):
		slot.clicked.connect(func(_index: int, button: int) -> void:
			if button == MOUSE_BUTTON_LEFT:
				press.call())


func _fill_slot(slot: InventorySlot, row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "" or bool(row.get("missing", false)) or not ItemDB.has_item(StringName(id)):
		slot.show_item(&"")
		if id != "" and slot.count_label != null:
			slot.count_label.text = "?"
		return
	slot.show_item(StringName(id), float(row.get("wear", 1.0)))
	var count := int(row.get("count", 0))
	if slot.count_label != null:
		slot.count_label.text = str(count) if count > 1 else ""


## The pockets, {} for an empty slot. Cash has its own buttons and is left out.
func _pocket_rows() -> Array:
	var out: Array = []
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return out
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Dictionary = slots[i]
		var id := String(row.get("id", ""))
		if id == "" or int(row.get("count", 0)) <= 0 or id == String(GameState.CASH_ID):
			out.append({})
			continue
		out.append({"slot": i, "id": id, "count": int(row.get("count", 0)), "wear": Inventory.wear_of(row),
			"name": ItemDB.display_name(StringName(id)) if ItemDB.has_item(StringName(id)) else id})
	return out


## The pocket slot with the most cash: {slot, id, count}, {} without any.
func _cash_slot() -> Dictionary:
	var best := {}
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return best
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Dictionary = slots[i]
		if String(row.get("id", "")) == String(GameState.CASH_ID) and int(row.get("count", 0)) > int(best.get("count", 0)):
			best = {"slot": i, "id": String(GameState.CASH_ID), "count": int(row.get("count", 0))}
	return best


# ------------------------------------------------------------------ the clock on the screen

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpGangHeistHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud = root
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -310.0
	box.offset_bottom = -240.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = _hud_text(UITheme.FONT_MD, UITheme.TEXT, true)
	box.add_child(_hud_label)
	var back := ColorRect.new()
	back.color = UITheme.PANEL_LIGHT
	back.custom_minimum_size = Vector2(400, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(back)
	_hud_fill = ColorRect.new()
	_hud_fill.color = UITheme.ACCENT
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill.size = Vector2(0, 8)
	back.add_child(_hud_fill)
	_hud_sub = _hud_text(UITheme.FONT_MD, UITheme.TEXT, false)
	box.add_child(_hud_sub)
	root.visible = false
	return root


func _hud_text(size: int, color: Color, title_font: bool) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_label(l, title_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _draw_hud() -> void:
	if not is_instance_valid(_hud):
		return
	_hud.visible = not _run.is_empty() and (_on() or _preview)
	if not _hud.visible:
		return
	var total := maxf(float(_run.get("total", 1)), 1.0)
	var left := int(_run.get("left", 0))
	_hud_label.text = "%s   %d:%02d" % [String(_run.get("name", "")), left / 60, left % 60]
	_hud_sub.text = run_text(_run)
	var back := _hud_fill.get_parent() as Control
	_hud_fill.size = Vector2(back.size.x * clampf(1.0 - left / total, 0.0, 1.0), back.size.y)


## What this player does now, in a few words.
func run_text(run: Dictionary) -> String:
	var attack: bool = String(run.get("side", "")) == "attack"
	if String(run.get("phase", "")) == "warn":
		return hood.t("The doors open soon") if attack else hood.t("They're coming. Get there")
	if bool(run.get("contested", false)):
		return hood.t("Contested. Clear them out") if attack else hood.t("The clock stands still")
	if bool(run.get("inside", false)):
		return hood.t("Hold the ground floor")
	return hood.t("Get to the ground floor") if attack else hood.t("Stand on the ground floor")


func _process(delta: float) -> void:
	if not _run.is_empty() and not _preview and Time.get_ticks_msec() - _run_ms > RUN_STALE_MS:
		take_run({})
	_pins_in -= delta
	if _pins_in <= 0.0:
		_pins_in = PINS_EVERY
		_sync_pins()


# ------------------------------------------------------------------ the compass and the map

func _sync_pins() -> void:
	var want := {}
	if _on() and not _preview:
		var run_at := _spot(_run.get("at"))
		if run_at != Vector3.INF:
			want[PIN_HEIST] = run_at
		var mine_at := _spot((_state.get("mine", {}) as Dictionary).get("at"))
		if mine_at != Vector3.INF and not want.has(PIN_HEIST):
			want[PIN_HQ] = mine_at
	if not want.is_empty():
		_register_pins()
	for id: StringName in _pins.keys():
		if not want.has(id):
			if is_instance_valid(_pins[id]):
				(_pins[id] as Node).queue_free()
			_pins.erase(id)
	for id: StringName in want:
		var node: Node3D = _pins.get(id)
		if node == null:
			node = Node3D.new()
			node.name = String(id)
			node.add_to_group(id)
			add_child(node)
			_pins[id] = node
		if node.global_position != want[id]:
			node.global_position = want[id]


func _register_pins() -> void:
	var have := {}
	for source: Dictionary in CompassCatalog.all_sources():
		have[source.get("id", &"")] = true
	if not have.has(PIN_HQ):
		CompassCatalog.register({"id": PIN_HQ, "group": PIN_HQ, "color": Color(0.90, 0.62, 0.22), "glyph": &"block",
			"title": "Headquarters", "label": "Your gang's building.", "far": 60.0})
	if not have.has(PIN_HEIST):
		CompassCatalog.register({"id": PIN_HEIST, "group": PIN_HEIST, "color": Color(0.86, 0.28, 0.24), "glyph": &"block",
			"title": "Heist", "label": "Hold the ground floor.", "near": 600.0, "far": 700.0})


static func _spot(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return Vector3.INF
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


# ------------------------------------------------------------------ the phone: for views/gang_deals.gd

func has_mode(mode: String) -> bool:
	return MODES.has(mode)


## gang_deals.gd: another gang, or none, and what we hold is not ours to show any more.
func gang_is(gang_id: String) -> void:
	if _preview:
		return
	_stash = {}
	take_run({})
	take_state({})
	if gang_id != "" and _on():
		_ask({"op": "state"})


func gang_rows(contacts: Object, entry: Dictionary) -> void:
	if not _on():
		return
	var mine: Dictionary = _state.get("mine", {})
	contacts.call(&"_line", entry, hood.t("Headquarters"), hood.t("None") if mine.is_empty() else hood.t("Yours"),
		GREY if mine.is_empty() else GOOD, _open_hqs)


func title(mode: String) -> String:
	if mode == "hq_site":
		return String(_site_row(_site).get("name", hood.t("Headquarters")))
	return hood.t("Use a lease") if mode == "hq_lease" else hood.t("Headquarters")


func back(mode: String) -> String:
	return "gang" if mode == "hqs" else "hqs"


func settle(contacts: Object, mode: String) -> String:
	var gang: Variant = contacts.get(&"_gang")
	if not _on() or not gang is Dictionary or ((gang as Dictionary).get("gang", {}) as Dictionary).is_empty() \
			or bool((gang as Dictionary).get("seized", false)):
		return "gang"
	if mode == "hq_site" and _site_row(_site).is_empty():
		return "hqs"
	if mode == "hq_lease" and _leases().is_empty():
		return "hqs"
	return mode


func fill(contacts: Object, entry: Dictionary, mode: String) -> void:
	if not bool(_state.get("ok", false)):
		contacts.call(&"_note", entry, String(_state.get("reason", hood.t("Asking the server..."))))
		return
	match mode:
		"hq_site":
			_fill_site(contacts, entry)
		"hq_lease":
			_fill_leases(contacts, entry)
		_:
			_fill_hqs(contacts, entry)


func _open_hqs() -> void:
	_contacts().call(&"_go", "hqs")
	_ask({"op": "state"})


func _open_site(site: String) -> void:
	_site = site
	_contacts().call(&"_go", "hq_site")


func _fill_hqs(contacts: Object, entry: Dictionary) -> void:
	var mine: Dictionary = _state.get("mine", {})
	if mine.is_empty():
		contacts.call(&"_note", entry, hood.t("Your gang has no headquarters. Take a building, or the boss picks a lease."))
	else:
		contacts.call(&"_line", entry, String(mine.get("name", "")), "", GOOD, Callable(), hood.t("Your headquarters"))
		if not bool(mine.get("lease", false)):
			if int(mine.get("safe_left", 0)) > 0:
				contacts.call(&"_line", entry, hood.t("No heist for"), _left(int(mine.get("safe_left", 0))))
			contacts.call(&"_line", entry, hood.t("Doors"), hood.t("Locked") if bool(mine.get("locked", true))
				else hood.t("Open"), WHITE if bool(mine.get("locked", true)) else WARN)
		if bool(_state.get("boss", false)):
			_asks_first(contacts, entry, hood.t("Give it up"), hood.t("What is in the stash stays there.")
				if not bool(mine.get("lease", false)) else hood.t("The lease stays yours."),
				{"op": "give_up", "sure": true})
	if not _leases().is_empty():
		contacts.call(&"_line", entry, hood.t("Use a lease"), str(_leases().size()), WHITE,
			func() -> void: contacts.call(&"_go", "hq_lease"))
	(entry["list"] as VBoxContainer).add_child(_Row.head(hood.t("In the city")))
	var any := false
	for row: Dictionary in _sites():
		any = true
		contacts.call(&"_line", entry, String(row.get("name", "")), "", WHITE, _open_site.bind(String(row.get("id", ""))),
			_holder_word(row))
	if not any:
		contacts.call(&"_note", entry, hood.t("No buildings to take."))


func _fill_site(contacts: Object, entry: Dictionary) -> void:
	var row := _site_row(_site)
	contacts.call(&"_line", entry, hood.t("Where"), String(row.get("area", "")))
	contacts.call(&"_line", entry, hood.t("Held by"), "", WHITE, Callable(), _holder_word(row))
	if int(row.get("safe_left", 0)) > 0:
		contacts.call(&"_line", entry, hood.t("No heist for"), _left(int(row.get("safe_left", 0))))
	if String(row.get("held", "")) == "ours":
		return
	if bool(row.get("war", false)):
		contacts.call(&"_line", entry, hood.t("Between you"), hood.t("At war"), BAD)
	var rest := int(_state.get("rest_left", 0))
	if rest > 0:
		contacts.call(&"_line", entry, hood.t("You lie low for"), _left(rest), WARN)
	if String(row.get("held", "")) == "theirs" and not bool(row.get("war", false)):
		if bool(_state.get("lead", false)):
			_asks_first(contacts, entry, hood.t("Declare war"),
				hood.t("War starts at once and peace needs both of you."),
				{"op": "war", "site": _site, "sure": true})
		else:
			contacts.call(&"_note", entry, hood.t("Your boss has to declare war first."))
	var rules: Dictionary = _state.get("rules", {})
	contacts.call(&"_note", entry, String(hood.t("Start it at the building from the quick menu, with %d or more of you. Hold the "
		+ "ground floor for %s.")) % [int(rules.get("crew", 2)), _left(int(rules.get("hold", 300)))])


func _fill_leases(contacts: Object, entry: Dictionary) -> void:
	contacts.call(&"_note", entry, hood.t("You keep paying the rent. No gang stash, and nobody can take it in a heist."))
	for row: Dictionary in _leases():
		_asks_first(contacts, entry, String(row.get("name", "")),
			hood.t("This place becomes the headquarters."), {"op": "lease", "lease": String(row.get("id", ""))}, WHITE)


## A button that says what it does on the question screen first (contacts.gd ask_sure); YES sends `request`.
func _asks_first(contacts: Object, entry: Dictionary, text: String, warning: String, request: Dictionary, colour := BAD) -> void:
	var press := func() -> void:
		contacts.call(&"ask_sure", text, [String(contacts.call(&"_screen_title")), warning], _ask.bind(request))
	contacts.call(&"_act", entry, text, press, colour)


func _redraw_phone() -> void:
	var contacts := _contacts()
	if contacts != null and (MODES.has(String(contacts.get(&"_mode"))) or String(contacts.get(&"_mode")) == "gang"):
		contacts.call(&"_refresh")


# ------------------------------------------------------------------ for the tester

## Draws made-up data and sends nothing, until preview({}).
func preview(state: Dictionary, stash: Dictionary = {}, run: Dictionary = {}) -> void:
	_preview = not state.is_empty()
	_state = state
	_stash = stash
	_run = run
	_run_ms = Time.get_ticks_msec()
	_sure = ""
	_said = ""
	_draw_hud()
	_refresh()
	if not _preview and _on():
		_ask({"op": "state"})


# ------------------------------------------------------------------ helpers

func _contacts() -> Object:
	var found: Variant = Engine.get_meta(CONTACTS) if Engine.has_meta(CONTACTS) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _sites() -> Array:
	var rows: Variant = _state.get("sites", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _site_row(site: String) -> Dictionary:
	for row: Dictionary in _sites():
		if String(row.get("id", "")) == site:
			return row
	return {}


func _leases() -> Array:
	var rows: Variant = _state.get("leases", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _holder_word(row: Dictionary) -> String:
	match String(row.get("held", "")):
		"ours":
			return hood.t("Your gang")
		"theirs":
			return String(row.get("gang", ""))
	return hood.t("Harbour Boys")


func _left(seconds: int) -> String:
	if seconds < 3600:
		var minutes := maxi(ceili(seconds / 60.0), 1)
		return String(hood.t("%d min")) % minutes
	return String(hood.t("%d h")) % ceili(seconds / 3600.0)


static func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return "$" + digits + out
