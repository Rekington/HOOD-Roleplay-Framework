extends Node
## The bar of the home network's hand work (feature `home_network`; messages: docs/home_network.md). MIT License, Copyright (c)
## 2026 Rekington. The server (modules/netmap.gd, modules/print_jobs.gd) decides everything.
##
## A box has no page any more (Rekington, 2026-12-22: "it must be managed from the terminal"). At a Home Hub, Switch, Router,
## Desk Printer or the internet slot only the hand works: a cable in and out, the reset button, paper and ink, the sheets
## (parts/net_world.gd says which). What a box is doing and its settings are on a computer: the Network Map and Printers.
##
## What is left here: the server's timer (`net_job`) as a bar low on the screen while a hand works: a cable plugged or
## unplugged, the reset button held, paper or ink going in. Walking off or E again stops it (the server's).
## Tester: preview_job(job), report().
## Game and loader pieces used: hood.ui.text / add_hud, UITheme.

const META := &"hood_rp_net_hub"
const FEATURE := "home_network"

var hood
var net: Node
var _job := {}                    # {seconds, from_ms, text, n, of}
var _hud: Control
var _hud_label: Label
var _hud_back: ColorRect
var _hud_fill: ColorRect


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on("net_job", _on_job)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_end())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" and not net.feature_on(FEATURE):
			_end())
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## There is no page at a box: never open (parts/net_world.gd and the tester ask).
func is_open() -> bool:
	return false


func _end() -> void:
	_job = {}
	_draw_bar()


func _on_job(value: Variant) -> void:
	if not value is Dictionary or not net.feature_on(FEATURE):
		return
	_take_job(value)


func _take_job(d: Dictionary) -> void:
	var seconds := float(d.get("seconds", 0.0))
	if seconds <= 0.0:
		_job = {}
	else:
		_job = {"seconds": seconds, "from_ms": Time.get_ticks_msec(), "text": String(d.get("text", "")), "n": int(d.get("n", 1)),
			"of": int(d.get("of", 1))}
	_draw_bar()


# ------------------------------------------------------------------ the bar

func _process(_delta: float) -> void:
	_draw_bar()


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpNetHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = hood.ui.text("", false)
	_hud_label.name = "Line"
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_label)
	_hud_back = ColorRect.new()
	_hud_back.name = "Bar"
	_hud_back.color = UITheme.PANEL_LIGHT
	_hud_back.custom_minimum_size = Vector2(320, 8)
	_hud_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill = ColorRect.new()
	_hud_fill.name = "Fill"
	_hud_fill.color = UITheme.ACCENT
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_back.add_child(_hud_fill)
	box.add_child(_hud_back)
	root.visible = false
	_hud = root
	return root


## One bar for the whole job: cable n of `of`, and how far that one is.
func _draw_bar() -> void:
	set_process(not _job.is_empty())
	if is_instance_valid(_hud):
		_hud.visible = not _job.is_empty()
	if _job.is_empty() or not is_instance_valid(_hud):
		return
	var part := clampf((Time.get_ticks_msec() - int(_job["from_ms"])) / (float(_job["seconds"]) * 1000.0), 0.0, 1.0)
	var of := maxi(int(_job["of"]), 1)
	var done := clampf((float(int(_job["n"]) - 1) + part) / float(of), 0.0, 1.0)
	_hud_label.text = _job_words()
	_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)


func _job_words() -> String:
	var text := String(_job.get("text", ""))
	if text == "":
		text = hood.t("Working")
	return "%s (%d / %d)" % [text, int(_job["n"]), int(_job["of"])] if int(_job["of"]) > 1 else text


# ------------------------------------------------------------------ for the tester

## Shows a made-up net_job; {} or seconds 0 ends it.
func preview_job(job: Dictionary) -> void:
	_take_job(job)


## {bar: shown, text}.
func report() -> Dictionary:
	return {"bar": is_instance_valid(_hud) and _hud.visible, "text": _hud_label.text if is_instance_valid(_hud_label) else ""}
