extends Node
## The house list, client side (step 6; server modules/house_list.gd, docs/house_list.md). MIT, by Rekington.
## Shows only:
## - The bar while boxes are filled back from the vault (`house_fill_step`), one box after the other, as the other bars.
## - A toast with the server's answer (`house_list_result`), wherever the phone is.
## The list itself is in the Leases app (views/lease_window.gd, "Stored here"). On a server that isn't ours nothing is
## sent here, so nothing shows.

const META := &"hood_rp_house_list"

var hood
var net: Node
var _step := {}            # {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	Engine.set_meta(META, self)
	net.on("house_fill_step", _on_step)
	net.on("house_list_result", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("text", "")) != "":
			hood.ui.toast(String(d["text"]), 1 if bool((d as Dictionary).get("ok", false)) else 2))
	net.active_changed.connect(func(_on: bool) -> void:
		_step = {}
		_show())
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 4.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": str(data.get("label", "")), "stop": str(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


## True while a bar shows (the Leases app shows STOP then).
func filling() -> bool:
	return not _step.is_empty()


# ------------------------------------------------------------------ the bar

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpHouseFillHud"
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
	var done := clampf(float(_step["from"]) + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


func _process(_delta: float) -> void:
	_draw_step()
