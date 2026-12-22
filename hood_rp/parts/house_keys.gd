extends Node
## House keys on this computer (M9, switch `house_keys`; server modules/house_keys.gd, docs/house_keys.md). MIT, by Rekington.
##
## - The item `hood_rp_house_key`, always registered (also with the switch off), so kept keys stay in saves.
## - The bar of a step (house_key_step): cutting a key at the hardware store, changing the locks at home.
## - LOOK AT KEY in the pockets menu (patches/kit_inventory_helpers.gd asks menu_entries): the server tells only you which
##   door it fits.
## - The Keys screen of a home you lease in the Leases app (views/lease_window.gd asks keys_text, fill_keys, ask).
## - The L prompt at a door you hold a working key to (views/door_key.gd asks opens). The server checks the pockets again
##   on every door, box and lock: this list only decides what the prompt says.
## Only shows and asks. Does nothing on a server that isn't ours. Engine.get_meta(&"hood_rp_house_keys").

const META := &"hood_rp_house_keys"
const FEATURE := "house_keys"
const ITEM_ID := &"hood_rp_house_key"
## Equal to hood_rp_server modules/house_keys.gd ITEM_FIELDS.
const ITEM_FIELDS := {
	"display_name": "House key",
	"description": "A door key.",
	"category": 3,              # ItemData.Category.TOOL
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.80, 0.70, 0.38),
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 1,             # ItemData.MeshKind.PLATE
	"mesh_size": Vector3(0.06, 0.004, 0.022),
}
const ASK_GAP_MS := 1500
const CHIP_AFFORD := Color(0.36, 0.86, 0.46)
const CHIP_SHORT := Color(0.86, 0.33, 0.30)
const CHIP_MINE := Color(0.93, 0.92, 0.86)

var hood: Node
var net: Node
var _pids: Array = []      # the homes the keys in our pockets open (house_keys_mine)
var _states := {}          # property_id -> the last house_keys_state
var _asked := {}           # property_id -> ticks ms
var _step := {}            # {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(hood_in: Node, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	Engine.set_meta(META, self)
	net.on("house_keys_mine", _on_mine)
	net.on("house_keys_state", _on_state)
	net.on("house_keys_result", _on_result)
	net.on("house_key_step", _on_step)
	net.active_changed.connect(_on_active)
	hood.ui.add_hud(_make_hud, "hood_rp")


func _on_mine(d: Variant) -> void:
	_pids = []
	if d is Dictionary and (d as Dictionary).get("pids") is Array:
		for pid: Variant in (d as Dictionary)["pids"]:
			_pids.append(str(pid))


func _on_state(d: Variant) -> void:
	if d is Dictionary and (d as Dictionary).get("property_id") is String:
		_states[String((d as Dictionary)["property_id"])] = (d as Dictionary).duplicate(true)


func _on_result(d: Variant) -> void:
	if d is Dictionary and String((d as Dictionary).get("text", "")) != "":
		hood.ui.toast(String((d as Dictionary)["text"]), 1 if bool((d as Dictionary).get("ok", false)) else 2)
		_asked.clear()


func _on_active(_on: bool) -> void:
	_pids = []
	_states = {}
	_asked = {}
	_step = {}
	_show()


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


## views/door_key.gd: do the keys in our pockets open this home (so L locks and unlocks it)?
func opens(pid: String) -> bool:
	return is_on() and _pids.has(pid)


# ------------------------------------------------------------------ the pockets menu

## patches/kit_inventory_helpers.gd: what a right click on the item in slot `index` gets on top, [[label, Callable]].
func menu_entries(index: int, id: StringName) -> Array:
	if String(id) != String(ITEM_ID) or not is_on():
		return []
	return [["Look at key", func() -> void: net.request("house_keys", {"op": "look", "slot": index})]]


# ------------------------------------------------------------------ the Leases app (views/lease_window.gd)

## Asks the server for the keys out of a home, at most once per ASK_GAP_MS.
func ask(pid: String) -> void:
	var now := Time.get_ticks_msec()
	if not is_on() or now - int(_asked.get(pid, -100000)) < ASK_GAP_MS:
		return
	_asked[pid] = now
	net.request("house_keys", {"op": "state", "property_id": pid})


## The Keys row on a home's page: "2 of 3 out", "..." until the server answers.
func keys_text(pid: String) -> String:
	var state: Dictionary = _states.get(pid, {})
	ask(pid)
	if state.is_empty() or not bool(state.get("mine", false)):
		return "..."
	return hood.t("%d of %d out") % [(state.get("keys", []) as Array).size(), int(state.get("max", 0))]


## The Keys screen: change the locks, then every key out by its number. `row`: the phone kit (views/phone_row.gd).
func fill_keys(pid: String, row: GDScript) -> Array:
	ask(pid)
	var state: Dictionary = _states.get(pid, {})
	if state.is_empty():
		return [row.para(hood.t("Loading..."))]
	if not bool(state.get("mine", false)):
		return [row.para(hood.t("Only the one who leases it sees its keys."))]
	var price := int(state.get("locks_price", 0))
	var cash: int = GameState.cash_count()
	var out: Array = [row.grid([{"id": "Locks", "title": hood.t("Change the locks"), "press": _change_locks.bind(pid),
		"parts": [[GameState.format_money(price), CHIP_AFFORD if cash >= price else CHIP_SHORT]]}], {"columns": 1})]
	out.append(row.para(hood.t("From inside the home, %d s. Every key out stops working.") % int(state.get("locks_seconds", 0)),
		PhoneWindow.DIM))
	var keys: Array = state.get("keys", []) if state.get("keys") is Array else []
	out.append(row.row(hood.t("Keys out"), hood.t("%d of %d") % [keys.size(), int(state.get("max", 0))], CHIP_MINE))
	for key: Variant in keys:
		if key is Dictionary:
			out.append(row.row(hood.t("Key No. %d") % int((key as Dictionary).get("no", 0)),
				hood.t(String((key as Dictionary).get("made_text", "")))))
	if keys.is_empty():
		out.append(row.para(hood.t("No keys out. The hardware store cuts one for %s.") % GameState.format_money(int(state.get("copy_price", 0)))))
	out.append(row.para(hood.t("Whoever carries a key opens the doors and the boxes. Building and the lease stay yours."), PhoneWindow.DIM))
	return out


func _change_locks(pid: String) -> void:
	net.request("house_keys", {"op": "locks", "property_id": pid})


# ------------------------------------------------------------------ the bar

func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": String(data.get("label", "")), "stop": String(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


## Where the other steps have their line and bar (parts/bars.gd, views/territory.gd).
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpHouseKeyHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_label = hood.ui.text("", false)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_back = ColorRect.new()
	_back.color = UITheme.PANEL_LIGHT
	_back.custom_minimum_size = Vector2(320, 8)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_back)
	_fill = ColorRect.new()
	_fill.color = UITheme.ACCENT
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size = Vector2(0, 8)
	_back.add_child(_fill)
	_hud = root
	_show()
	return root


func _show() -> void:
	if not is_instance_valid(_hud):
		return
	_hud.visible = not _step.is_empty()
	_draw_step()


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var from := float(_step["from"])
	var done := clampf(from + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


func _process(_delta: float) -> void:
	_draw_step()
