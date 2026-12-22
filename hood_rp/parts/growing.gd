extends Node
## Growing coca, client side (F12.2, feature `coca_growing`; server hood_rp_server modules/growing.gd, docs/growing.md).
## MIT, by Rekington. Shows and asks only: the server checks the cutting, the pot and the distance.
##
## - The five coca items (ITEMS, the same fields as the server's), so pockets show them with their own pictures
##   (parts/item_looks.gd puts assets/items/<id>.png and our models on them).
## - LMB with a Coca Cutting in hand on a pot (the game's CanabisActions.pot_under) sends growing {op: "plant", pot}.
##   The bar: growing_step {on, seconds, done, label, stop}; a refusal (growing_result {ok: false, reason}) is a toast.
## - The look: a pot whose crop is "coca" (its var hood_rp_crop, patches/growing_pot.gd, sent by the server with the pot's
##   state) shows the game's plant in a lighter, yellower green and reads "Coca plant" / "Harvest coca"; a rack hook holding coca
##   ("hood_rp_kind" in its row) shows the game's bunch in the same green and is named Fresh or Dried Coca Leaves.
##   The game has one plant model, so coca is the weed plant in its own colour.
##
## Game pieces used: UIManager (local_player, gameplay_has_focus, is_chat_composing), CanabisActions.pot_under,
## CanabisPot (_interact, PlantPoint, Stage_n), CanabisDryRack (_slots, Sockets, Hung, Interact), Player (inventory
## selected_item_id, is_in_vehicle, carry), MeshInstance3D.material_overlay, hood.items.derive, hood.ui, UITheme.

const FEATURE := "coca_growing"
const CROP := "coca"
const CROP_FIELD := &"hood_rp_crop"
const KIND_FIELD := "hood_rp_kind"
const POT_GROUP := &"canabis_pot"
const RACK_GROUP := &"canabis_dry_rack"
const ACTION := &"use_item"
const LOOK_EVERY := 0.5
const LOOK_METRES := 40.0
const TINT := Color(0.78, 1.0, 0.32, 0.42)
const TINT_META := &"hood_rp_coca_tint"
const PROMPT_META := &"hood_rp_coca_prompt"
## Keep the item ids and ITEMS equal to hood_rp_server modules/growing.gd.
const SEED_ITEM := &"hood_rp_coca_seed"
const LEAF_ITEM := &"hood_rp_coca_leaf"
const DRY_ITEM := &"hood_rp_coca_dry"
const PASTE_ITEM := &"hood_rp_coca_paste"
const POWDER_ITEM := &"hood_rp_cocaine"
const ITEMS := {
	"hood_rp_coca_seed": {"base": "canabis_seed", "fields": {"display_name": "Coca Cutting",
		"description": "A rooted coca cutting. Hold it and LMB a pot that has soil.", "illegal": true, "max_stack": 10,
		"sell_value": 20, "buy_price": 250, "is_scrappable": false}},
	"hood_rp_coca_leaf": {"base": "canabis_grown", "fields": {"display_name": "Fresh Coca Leaves",
		"description": "A bunch of coca leaves off the plant. Hang it on a drying rack.", "illegal": true, "max_stack": 10,
		"sell_value": 30, "buy_price": 0, "is_scrappable": false}},
	"hood_rp_coca_dry": {"base": "canabis_dry", "fields": {"display_name": "Dried Coca Leaves",
		"description": "Dry coca leaves. At a crafting bench they become paste.", "illegal": true, "max_stack": 50,
		"sell_value": 25, "buy_price": 0, "is_scrappable": false}},
	"hood_rp_coca_paste": {"base": "canabis_dry", "fields": {"display_name": "Coca Paste",
		"description": "Rough grey paste. At a crafting bench, with battery acid, it becomes powder.", "illegal": true,
		"max_stack": 20, "sell_value": 95, "buy_price": 0, "is_scrappable": false}},
	"hood_rp_cocaine": {"base": "weed_pack", "fields": {"display_name": "Cocaine",
		"description": "A small taped bag of white powder. Very illegal.", "illegal": true, "max_stack": 50,
		"sell_value": 35, "buy_price": 0, "is_scrappable": false}},
}

var hood
var net: Node
var _step := {}             # {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null
var _look_in := 0.0
var _tint: StandardMaterial3D = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	register_items(hood)
	net.on("growing_step", _on_step)
	net.on("growing_result", func(d: Variant) -> void:
		if d is Dictionary and not bool((d as Dictionary).get("ok", false)):
			var why := str((d as Dictionary).get("reason", ""))
			if why != "":
				hood.ui.toast(hood.t(why), 0))
	net.active_changed.connect(func(_on: bool) -> void:
		_step = {}
		_show())
	hood.ui.add_hud(_make_hud, "hood_rp")


static func register_items(api) -> void:
	for id: String in ITEMS:
		var row: Dictionary = ITEMS[id]
		if ItemDB.has_item(StringName(id)) or not ItemDB.has_item(StringName(String(row["base"]))):
			continue
		api.items.derive(StringName(String(row["base"])), StringName(id), row["fields"], "hood_rp")


# ------------------------------------------------------------------ planting

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if net == null or not net.active or not net.feature_on(FEATURE):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	var me = UIManager.local_player
	if not me is Player or (me as Player).is_in_vehicle() or (me as Player).inventory == null:
		return
	if (me as Player).inventory.selected_item_id() != SEED_ITEM:
		return
	var pot := CanabisActions.pot_under(me as Player)
	if pot == null:
		return
	get_viewport().set_input_as_handled()
	net.request("growing", {"op": "plant", "pot": String(pot.get_path())})


# ------------------------------------------------------------------ the look

func _physics_process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_EVERY
	var cam: Camera3D = net.camera() if net != null else null
	if cam == null:
		return
	for node: Node in get_tree().get_nodes_in_group(POT_GROUP):
		if node is Node3D and (node as Node3D).global_position.distance_to(cam.global_position) <= LOOK_METRES:
			dress_pot(node)
	for node: Node in get_tree().get_nodes_in_group(RACK_GROUP):
		if node is Node3D and (node as Node3D).global_position.distance_to(cam.global_position) <= LOOK_METRES:
			dress_rack(node)


## A coca plant in its own green and name; any other pot as the game has it.
func dress_pot(pot: Node) -> void:
	var coca: bool = str(pot.get(CROP_FIELD)) == CROP and bool(pot.get(&"has_seed"))
	var point := pot.get_node_or_null(^"PlantPoint")
	if point != null:
		tint(point, coca)
	var interact: Variant = pot.get(&"_interact")
	if not interact is Object or not is_instance_valid(interact):
		return
	var ask := interact as Object
	var name_now: String = "Coca Plant" if coca else "Cannabis Pot"
	if str(ask.get(&"display_name")) != name_now:
		ask.set(&"display_name", name_now)
	# The look prompt comes from the pot's prompt_text ("Cannabis pot"): ours while it grows coca, the pot's own after.
	if coca and not ask.has_meta(PROMPT_META) and pot.has_method(&"can_harvest"):
		ask.set_meta(PROMPT_META, true)
		ask.set(&"prompt_provider", func(_player: Node) -> String:
			return "Harvest coca" if is_instance_valid(pot) and bool(pot.call(&"can_harvest")) else "Coca plant")
	elif not coca and ask.has_meta(PROMPT_META) and pot.has_method(&"prompt_text"):
		ask.remove_meta(PROMPT_META)
		ask.set(&"prompt_provider", Callable(pot, &"prompt_text"))


func dress_rack(rack: Node) -> void:
	var slots: Variant = rack.get(&"_slots")
	var sockets := rack.get_node_or_null(^"Sockets")
	if not slots is Array or sockets == null:
		return
	var markers := sockets.get_children().filter(func(n: Node) -> bool: return n is Marker3D)
	for i: int in mini(markers.size(), (slots as Array).size()):
		var slot: Variant = (slots as Array)[i]
		var coca: bool = slot is Dictionary and bool((slot as Dictionary).get("filled", false)) \
			and str((slot as Dictionary).get(KIND_FIELD, "")) == CROP
		var hung := (markers[i] as Node).get_node_or_null(^"Hung")
		if hung != null:
			tint(hung, coca)
		var area := (markers[i] as Node).get_node_or_null(^"Interact")
		if coca and area != null:
			var dry: bool = bool((slot as Dictionary).get("ready", false))
			var name_now: String = "Dried Coca Leaves" if dry else "Fresh Coca Leaves"
			if str(area.get(&"display_name")) != name_now:
				area.set(&"display_name", name_now)


## Puts our green over every mesh under `root` that has no overlay (on), or takes ours off again (off). Never takes
## another overlay off. -> how many meshes changed.
func tint(root: Node, on: bool) -> int:
	var count := 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if on and mesh.material_overlay == null:   # again after build mode's ghost colour was taken off
			mesh.material_overlay = _tint_material()
			mesh.set_meta(TINT_META, true)
			count += 1
		elif not on and mesh.has_meta(TINT_META):
			if mesh.material_overlay == _tint_material():
				mesh.material_overlay = null
			mesh.remove_meta(TINT_META)
			count += 1
	return count


func _tint_material() -> StandardMaterial3D:
	if _tint == null:
		_tint = StandardMaterial3D.new()
		_tint.albedo_color = TINT
		_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _tint


# ------------------------------------------------------------------ the bar

func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": str(data.get("label", "")), "stop": str(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpGrowingHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -240.0
	box.offset_bottom = -200.0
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


func _process(_delta: float) -> void:
	if not _step.is_empty():
		_draw_step()


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var done := clampf(float(_step["from"]) + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0),
		0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)
