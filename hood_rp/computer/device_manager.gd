extends HBoxContainer
## HOOD 2000: Device Manager: the whole machine as a tree, and beside it what the picked part is, where it sits and whether
## it works. It shows what the server already sends (pc_devices.gd) and changes nothing. While parts are still fitted from
## the desktop its owner gets a button to the case (hardware.gd, program `pc_case`); once the server says
## `hw.by_hand` they are fitted in the world and the button is gone. MIT License, Copyright (c) 2026 Rekington.

var picked := ""
var _os
var _tree: Control
var _side: VBoxContainer
var _all: Array = []
var _shown := 0                # hash of what the tree shows


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 8)
	_tree = os.tree([], _pick)
	_tree.custom_minimum_size.x = 250.0 * (1.2 if os.large else 1.0)
	add_child(_tree)
	_side = VBoxContainer.new()
	_side.name = "Side"
	_side.custom_minimum_size.x = 250.0 * (1.2 if os.large else 1.0)
	_side.add_theme_constant_override(&"separation", 8)
	add_child(_side)
	_fill()


func fill_toolbar(_box: HBoxContainer) -> void:
	pass


func refresh(_state: Dictionary) -> void:
	_fill()


func status_text() -> String:
	var odd := _all.filter(func(row: Dictionary) -> bool: return not bool(row["ok"])).size()
	return "%d devices" % _all.size() + (", %d without a driver" % odd if odd > 0 else "")


func _fill() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var Devices: GDScript = load(dir.path_join("pc_devices.gd"))
	_all = Devices.list(_os.state, load(dir.path_join("hardware.gd")), _os.registry.DISK_MB)
	var mark: int = hash([_all, _os.can_open("pc_case")])
	if mark == _shown:
		return
	_shown = mark
	var rows: Array = []
	for group: String in Devices.GROUPS:
		var under: Array = _all.filter(func(row: Dictionary) -> bool: return row["group"] == group)
		if not under.is_empty():
			rows.append({"id": "group_" + group, "text": Devices.GROUPS[group][0], "icon": Devices.GROUPS[group][1], "open": group in ["processor", "memory", "disk"],
				"rows": under.map(func(row: Dictionary) -> Dictionary:
					return {"id": row["id"], "text": row["name"], "icon": Devices.GROUPS[group][1] if bool(row["ok"]) else "warn"})})
	_tree.call(&"set_rows", [{"id": "machine", "text": _name(), "icon": "my_computer", "open": true, "rows": rows}])
	if picked == "" or _found(picked).is_empty():
		picked = "machine"
		_tree.call(&"pick", picked)
	_write()


func _name() -> String:
	var given: String = _os.access_text("name")
	return given if given != "" else "This computer"


func _found(id: String) -> Dictionary:
	for row: Dictionary in _all:
		if row["id"] == id:
			return row
	return {}


func _pick(id: String) -> void:
	picked = id
	_write()


func _words(text: String, part: String, heavy := false, color: Variant = null) -> void:
	if text == "":
		return
	var l: Label = _os.bold(text, 16, _os.TEXT) if heavy else _os.label(text, 15, _os.TEXT if color == null else color)
	l.name = part
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = _side.custom_minimum_size.x
	_side.add_child(l)


func _write() -> void:
	for old: Node in _side.get_children():
		_side.remove_child(old)
		old.queue_free()
	var row := _found(picked)
	if row.is_empty():
		var has: Dictionary = _os.hardware()
		_words(_name(), "Name", true)
		_words("%s, %s" % [_os.DEVICES[_os.device]["os"], _os.DEVICES[_os.device]["about"]], "What")
		_words("%d MB of memory\n%d MB of disk" % [has["ram"], has["disk"]], "Size")
		_words("Pick a part to see what it is.", "Hint", false, _os.TEXT_OFF)
	else:
		_words(row["name"], "Name", true)
		_words("Location: " + String(row["where"]), "Where")
		_words(row["says"], "What", false, _os.TEXT_OFF)
		_words("Device status:", "StatusHead")
		_words(row["status"], "Status", false, _os.TEXT if bool(row["ok"]) else _os.BAD)
	if _os.can_open("pc_case"):
		var b: Button = _os.button("Open the Case...", func() -> void: _os.open_program.call_deferred("pc_case"), Vector2(150, 34))
		b.name = "Case"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_side.add_child(b)
	_os.write_status()
