extends ScrollContainer
## HOOD 2000: the picked device of the Network Map as the target: its name, its settings and a ping in one place, and of a rack the
## machines on it: how full each tray is, the coin a miner mines, a name of its own. MIT License, Copyright (c) 2026 Rekington.
## docs/home_network.md, The target.
##
## It only asks (hood_rp_server modules/net_targets.gd: target_view, target_coin, target_name) and shows the answer. A tray is only read
## here: it is emptied by hand at the rack, and with coins in it another coin waits for that.

const STATES := {"run": "Running", "power": "No power", "full": "Tray full", "day": "Done today", "off": "Mining off"}
const KINDS := {"miner": "Miners", "printer": "Money printers"}
const AGAIN_MS := 4500         # an answer older than this is asked for again with the next state

var _os
var _page: Control             # netmap_view.gd
var _row := {}                 # the device, a row of net_view
var _got := {}                 # the last answer about its machines
var _slot := -1                # the picked machine
var _asked := -100000
var _pinged := ""
var _shown := 0                # hash of what the machines were made from
var _title: Label
var _rename: Button
var _settings: Button
var _ping: Button
var _says: Label
var _why: Label
var _tree: Control
var _one: VBoxContainer


func setup(os, page: Control) -> void:
	_os = os
	_page = page
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	var body := VBoxContainer.new()
	body.name = "Rows"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 6)
	add_child(body)
	_title = _os.bold("", 16, _os.TEXT)
	_title.name = "Title"
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(_title)
	var line := HFlowContainer.new()
	line.name = "Do"
	body.add_child(line)
	_rename = _os.button("Rename...", _page._rename, Vector2(100, 32))
	_rename.name = "DoRename"
	line.add_child(_rename)
	_settings = _os.button("Settings...", _page._settings, Vector2(100, 32))
	_settings.name = "DoSettings"
	line.add_child(_settings)
	_ping = _os.button("Ping", _do_ping, Vector2(80, 32))
	_ping.name = "DoPing"
	line.add_child(_ping)
	_says = _words("", "PingSays")
	_says.add_theme_font_override(&"font", _os.font("terminal"))
	_says.add_theme_font_size_override(&"font_size", _os.fs(18))
	body.add_child(_says)
	_why = _words("", "Why")
	body.add_child(_why)
	_tree = _os.tree([], _pick)
	_tree.name = "Machines"
	_tree.custom_minimum_size.y = 118.0 * (1.2 if _os.large else 1.0)
	_tree.size_flags_vertical = Control.SIZE_FILL
	body.add_child(_tree)
	_one = VBoxContainer.new()
	_one.name = "One"
	_one.add_theme_constant_override(&"separation", 4)
	body.add_child(_one)


func _words(text: String, called: String) -> Label:
	var said: Label = _os.label(text, 15, _os.TEXT)
	said.name = called
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 100
	said.visible = text != ""
	return said


## The device to act on. `slot`: a machine on it to begin with, -1 for the one that was picked.
func show_for(row: Dictionary, slot := -1) -> void:
	var other: bool = String(row["nid"]) != String(_row.get("nid", ""))
	_row = row
	if other:
		_got = {}
		_slot = -1
		_pinged = ""
		_says.text = ""
		_says.visible = false
		_shown = 0
	if slot >= 0:
		_slot = slot
	_title.text = String(row["name"])
	_rename.disabled = not _page._may_rename()
	_settings.visible = _page._may_set()
	_ping.disabled = str(row.get("ip", "")) == ""
	if _ping.disabled and _pinged == "":
		_says.text = "It has no address."
		_says.visible = true
	if String(row["kind"]) == "rack" and other:
		_ask()
	_fill()


## Fresh numbers came for the computer: ours are asked for again, when they are old.
func again() -> void:
	if String(_row.get("kind", "")) == "rack" and Time.get_ticks_msec() - _asked >= AGAIN_MS:
		_ask()


func _ask() -> void:
	_asked = Time.get_ticks_msec()
	_os.ask("target_view", {"nid": String(_row["nid"])})


func _do_ping() -> void:
	var to := str(_row.get("ip", ""))
	if to != "" and _os.ask_for(_ping, "net_ping", {"to": to}):
		_pinged = to
		_says.text = "Pinging %s" % to
		_says.visible = true


func heard(d: Dictionary) -> void:
	if str(d.get("kind", "")) == "net_ping" and _pinged != "" and str(d.get("to", "")) == _pinged:
		_says.text = "Reply from %s: time%s" % [str(d.get("ip", "")), "<1ms" if int(d.get("ms", 1)) < 1 else "=%dms" % int(d.get("ms", 1))] if bool(d.get("ok", false)) else str(d.get("why", "Request timed out."))
		_says.visible = true
	elif str(d.get("kind", "")) == "net_target" and str(d.get("nid", "")) == str(_row.get("nid", "")):
		_asked = Time.get_ticks_msec()
		_got = d
		_fill()


# ------------------------------------------------------------------ the machines of a rack

func _rows() -> Array:
	return (_got["rows"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if _got.get("rows") is Array else []


func _machine() -> Dictionary:
	for row: Dictionary in _rows():
		if int(row.get("index", -1)) == _slot:
			return row
	return {}


static func called(row: Dictionary) -> String:
	return str(row["name"]) if str(row.get("name", "")) != "" else "%s %s" % [str(row.get("size", "")).capitalize(), str(row.get("kind", "machine"))]


## How full a tray is, 0 to 1.
static func full_of(row: Dictionary) -> float:
	return clampf(float(row.get("tray", 0.0)) / float(row["cap"]), 0.0, 1.0) if float(row.get("cap", 0.0)) > 0.0 else 0.0


## The machines as a tree: the kinds, and under each its machines by their shelf. Pure.
static func tree_rows(rows: Array) -> Array:
	var out: Array = []
	for kind: String in KINDS:
		var under: Array = rows.filter(func(row: Dictionary) -> bool: return str(row.get("kind", "")) == kind)
		if not under.is_empty():
			out.append({"id": "kind_" + kind, "text": "%s (%d)" % [KINDS[kind], under.size()], "icon": "net_rack", "open": true, "rows": under.map(func(row: Dictionary) -> Dictionary:
				var tail := "no answer" if str(row.get("status", "")) == "vlan" else "%d%%" % floori(full_of(row) * 100.0)
				return {"id": "slot_%d" % int(row.get("index", -1)), "text": "%d  %s, %s" % [int(row.get("shelf", 0)), called(row), tail], "icon": ""})})
	return out


func _pick(id: String) -> void:
	if id.begins_with("slot_"):
		_slot = int(id.trim_prefix("slot_"))
		_fill()


func _fill() -> void:
	var rack := String(_row.get("kind", "")) == "rack"
	var rows := _rows()
	var says := ""
	if rack and _got.is_empty():
		says = "Asking the rack. One moment."
	elif rack and not bool(_got.get("ok", false)):
		says = str(_got.get("why", "No answer."))
	elif rack and rows.is_empty():
		says = "No machine stands on it."
	_why.text = says
	_why.visible = says != ""
	_tree.visible = rack and not rows.is_empty()
	_one.visible = _tree.visible
	if not _tree.visible:
		return
	if _machine().is_empty():
		_slot = int(rows[0].get("index", -1))
	var mark := hash([rows, _slot, _got.get("coins"), _got.get("mining")])
	if mark == _shown:
		return
	_shown = mark
	_tree.call(&"set_rows", tree_rows(rows))
	_tree.call(&"pick", "slot_%d" % _slot)
	_fill_one(_machine())


func _coin(id: String, field: String) -> String:
	for coin: Variant in (_got["coins"] if _got.get("coins") is Array else []):
		if coin is Dictionary and str(coin.get("id", "")) == id:
			return str(coin.get(field, id))
	return id


## The picked machine: its tray, its coin and its name. The keys stay on the button they were on.
func _fill_one(row: Dictionary) -> void:
	var had := ""
	for child: Node in _one.find_children("*", "Button", true, false):
		if (child as Button).has_focus():
			had = String(child.name)
	for child: Node in _one.get_children():
		_one.remove_child(child)
		child.queue_free()
	var Room: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("press_room.gd"))
	var head: Label = _os.bold("%s, shelf %d" % [called(row), int(row.get("shelf", 0))], 15, _os.TEXT)
	head.name = "Machine"
	head.clip_text = true
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_one.add_child(head)
	if str(row.get("address", "")) != "":
		var at := _words("%s, VLAN %d" % [str(row["address"]), int(row.get("vlan", 0))], "Address")
		at.add_theme_font_override(&"font", _os.font("terminal"))
		at.add_theme_font_size_override(&"font_size", _os.fs(18))
		_one.add_child(at)
	if str(row.get("status", "")) == "vlan":
		_one.add_child(_words("No answer: this computer has no address in VLAN %d. Its port has to be a Trunk with it." % int(row.get("vlan", 0)), "NoAnswer"))
		return
	var miner := str(row.get("kind", "")) == "miner"
	var tag := _coin(str(row.get("coin", "")), "tag")
	var tray := "%s of %s %s" % [Room.coins(float(row.get("tray", 0.0))), Room.coins(float(row.get("cap", 0.0))), tag] if miner \
		else "$%s of $%s" % [Room.commas(int(floorf(float(row.get("tray", 0.0))))), Room.commas(int(row.get("cap", 0)))]
	_one.add_child(_words("%s. Tray: %s" % [str(STATES.get(str(row.get("status", "")), "")), tray], "Tray"))
	var bar: ProgressBar = _os.progress(Vector2(160, 20))
	bar.max_value = 1.0
	bar.value = full_of(row)
	_one.add_child(bar)
	_one.add_child(_words("The tray is emptied by hand, at the rack.", "ByHand"))
	if miner:
		_coins(row)
	var name_it: Button = _os.button("Name It...", _name_it, Vector2(110, 32))
	name_it.name = "NameIt"
	name_it.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_one.add_child(name_it)
	var back := _one.find_child(had, true, false) as Button if had != "" else null
	if back != null and not back.disabled:
		_os.focus(back)


## The coins to choose from, as in Rig Setup.
func _coins(row: Dictionary) -> void:
	var waits := str(row.get("pending", ""))
	_one.add_child(_words("It mines %s%s." % [_coin(str(row.get("coin", "")), "name"), ", then %s once you collect the tray" % _coin(waits, "name") if waits != "" else ""], "Mines"))
	var line := HFlowContainer.new()
	line.name = "Coins"
	_one.add_child(line)
	var want := waits if waits != "" else str(row.get("coin", ""))
	for coin: Variant in (_got["coins"] if _got.get("coins") is Array else []):
		if not coin is Dictionary:
			continue
		var id := str(coin.get("id", ""))
		var b: Button = _os.button(str(coin.get("name", id)), Callable(), Vector2(128, 32))
		b.name = "Coin_" + id
		b.clip_text = false   # as wide as the name of the coin
		b.toggle_mode = true
		b.set_pressed_no_signal(id == want)
		b.disabled = not bool(_got.get("mining", false)) or str(row.get("status", "")) == "power"
		if id == want:
			b.add_theme_stylebox_override(&"pressed", _os.bevel(_os.look["accent"], true))
			b.add_theme_stylebox_override(&"hover_pressed", _os.bevel(_os.look["accent"], true))
		b.pressed.connect(func() -> void:
			_shown = 0   # the answer draws the buttons as they really are
			_os.ask_for(b, "target_coin", {"nid": String(_row["nid"]), "index": int(row["index"]), "size": str(row.get("size", "")), "coin": id}))
		line.add_child(b)


func _name_it() -> void:
	var row := _machine()
	if row.is_empty():
		return
	var ask := {"nid": String(_row["nid"]), "index": int(row["index"])}
	_os.ask_name(self, "Name of this Machine", called(row), func(text: String) -> String:
		_os.ask_for(_one.find_child("NameIt", true, false) as Button, "target_name", ask.merged({"name": text}))
		return "")
