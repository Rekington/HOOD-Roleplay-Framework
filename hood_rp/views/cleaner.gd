extends Node
## The cleaner, client side (F9.2, feature `cleaner`; server hood_rp_server modules/cleaner.gd, docs/cleaner.md).
## MIT, by Rekington. Shows and asks only: the server checks the kit, the body, the distance and the duty.
##
## - The Body Bag Kit item (KIT_ITEM, the same fields as the server's), so pockets show it with its own picture.
## - Z ring on a player: BODY BAG (while we carry a kit; never on a police phone) sends cleaner {op: "bag", to}, and
##   STOP THEM (while that player is bagging, shared `cleaner` busy) sends cleaner {op: "stop", to}.
## - Z with nobody in front (views/interact.gd on_no_target, after body_bags'): a dead NPC body in front and a kit in
##   the pockets sends cleaner {op: "bag"}.
## - The bar: cleaner_step {on, seconds, done, label, stop}, for the cleaner, the body, who stands near, and a player
##   who is held after being bagged. A refusal (cleaner_result {ok: false, reason}) is a toast.
##
## Game pieces used: UIManager.local_player (inventory.count_of), the "npc" group (is_dead, is_ragdolling,
## ragdoll_grab_position), hood.ui.add_hud / toast / text, hood.items.derive, UITheme.

const FEATURE := "cleaner"
## Keep the next three equal to hood_rp_server modules/cleaner.gd.
const KIT_ITEM := &"hood_rp_bag_kit"
const KIT_BASE := &"gear"
const KIT_FIELDS := {
	"display_name": "Body Bag Kit",
	"description": "Heavy black bags, ties and gloves. Five bags. For cleaning up.",
	"illegal": true,
	"max_stack": 1,
	"sell_value": 25,
	"buy_price": 2000,
	"is_scrappable": false,
}
const REACH := 2.2          # metres, a little inside the server's reach
const AIM_CONE := 0.8       # radians either side of where the camera looks

var hood
var net: Node
var _step := {}             # {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	register_item(hood)
	net.on("cleaner_step", _on_step)
	net.on("cleaner_result", func(d: Variant) -> void:
		if d is Dictionary and not bool((d as Dictionary).get("ok", false)):
			var why := String((d as Dictionary).get("reason", ""))
			if why != "":
				hood.ui.toast(hood.t(why), 0))
	net.active_changed.connect(func(_on: bool) -> void:
		_step = {}
		_show())
	hood.ui.add_hud(_make_hud, "hood_rp")
	_register.call_deferred()   # views/interact.gd loads after this file


static func register_item(api) -> void:
	if ItemDB.has_item(KIT_ITEM) or not ItemDB.has_item(KIT_BASE):
		return
	api.items.derive(KIT_BASE, KIT_ITEM, KIT_FIELDS, "hood_rp")


func _register() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	menu.add("cleaner_bag", {"label": "BODY BAG", "who": "player", "order": 75, "feature": FEATURE, "illegal": true,
		"show": _has_kit, "run": func(peer: int) -> void: net.request("cleaner", {"op": "bag", "to": peer})})
	menu.add("cleaner_stop", {"label": "STOP THEM", "who": "player", "order": 76, "feature": FEATURE,
		"show": func() -> bool: return _busy(int(menu.call(&"target_peer"))),
		"run": func(peer: int) -> void: net.request("cleaner", {"op": "stop", "to": peer})})
	if menu.has_method(&"on_no_target"):
		menu.on_no_target("cleaner", _on_z, _can_bag_now)


## Is this player bagging a body right now? (shared `cleaner` busy)
func _busy(peer: int) -> bool:
	var value: Variant = net.shared(FEATURE, {})
	return peer > 0 and value is Dictionary and (value as Dictionary).get("busy") is Array \
		and ((value as Dictionary)["busy"] as Array).any(func(p: Variant) -> bool: return int(p) == peer)


func _has_kit() -> bool:
	var me = UIManager.local_player
	return me != null and is_instance_valid(me) and me.get(&"inventory") != null and int(me.inventory.count_of(KIT_ITEM)) > 0


## Z with nobody in front: a dead body there and a kit with us, then ask the server. True = used.
func _on_z() -> bool:
	if not _can_bag_now():
		return false
	net.request("cleaner", {"op": "bag"})
	return true


func _can_bag_now() -> bool:
	return net.feature_on(FEATURE) and _has_kit() and _body_in_front() != null


func _body_in_front() -> Node:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return null
	var cam := net.camera() as Camera3D
	var from: Vector3 = cam.global_position if cam != null else (me as Node3D).global_position
	var look: Vector3 = -cam.global_transform.basis.z if cam != null else -(me as Node3D).global_transform.basis.z
	var best: Node = null
	var best_score := INF
	for node: Node in get_tree().get_nodes_in_group(&"npc"):
		if not is_instance_valid(node) or not node.has_method(&"is_dead") or not node.has_method(&"ragdoll_grab_position"):
			continue
		if not bool(node.call(&"is_dead")) or not bool(node.call(&"is_ragdolling")):
			continue
		var at: Vector3 = node.call(&"ragdoll_grab_position")
		var distance := (me as Node3D).global_position.distance_to(at)
		if distance > REACH or look.angle_to(at - from) > AIM_CONE:
			continue
		var score := look.angle_to(at - from) + distance * 0.05
		if score < best_score:
			best_score = score
			best = node
	return best


# ------------------------------------------------------------------ the bar

func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": String(data.get("label", "")), "stop": String(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpCleanerHud"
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
