

## HOOD RP kit (hood_rp mod.json; views/kit.gd, docs/kit.md). MIT License, Copyright (c) 2026 Rekington.
## While Engine meta hood_rp_kit says you are kitted, the game's own wanted meter shows your suspicion level (J2,
## level_title() and level_color() there: DISGUISED - LOW SUSPICION green, INVESTIGATE - MEDIUM SUSPICION amber,
## WANTED - HIGH SUSPICION red), full, for as long as it lasts, and one line under it (same title font and colour,
## outlined) says how long until you may put your gear away. The title shrinks to fit like the game's own, and the
## meter widens (both ways) only when even the smallest size does not fit; it is put back when you stop. Otherwise
## false, and the game's own police HUD runs as always (the line hides).
func __hood_rp_kit_wanted() -> bool:
	var __kw_kit: Variant = Engine.get_meta(&"hood_rp_kit") if Engine.has_meta(&"hood_rp_kit") else null
	var __kw_on: bool = __kw_kit is Object and (__kw_kit as Object).has_method(&"wanted_on") \
		and bool((__kw_kit as Object).call(&"wanted_on"))
	if wanted_meter == null:
		return false
	var __kw_line := wanted_meter.get_node_or_null(^"HoodRpKitLine") as Label
	if not __kw_on or _death_recap_open():
		if __kw_line != null:
			__kw_line.visible = false
		__hood_rp_kit_unwiden()
		return false
	_update_cuff_meter(0.0)
	var __kw_title := String((__kw_kit as Object).call(&"level_title")) if (__kw_kit as Object).has_method(&"level_title") \
		else "WANTED"
	var __kw_color: Color = (__kw_kit as Object).call(&"level_color") if (__kw_kit as Object).has_method(&"level_color") \
		else WANTED_TEXT
	var __kw_key := StringName("hood_rp_kit|" + __kw_title)
	var __kw_new := _wanted_shown != __kw_key
	if __kw_new:
		# our own status name, so the game's _show_wanted_status sets its own text again once we stop
		_wanted_shown = __kw_key
		__hood_rp_kit_title(__kw_title, __kw_color)
	if not wanted_meter.visible:
		wanted_meter.visible = true
		_pop_wanted()
		Sfx.play_ui(&"destroy", -18.0)
	elif __kw_new:
		_pop_wanted()
	if wanted_fill != null:
		wanted_fill.anchor_right = 1.0
		wanted_fill.offset_right = -1.0
		wanted_fill.color = __kw_color
	if __kw_line == null:
		__kw_line = Label.new()
		__kw_line.name = "HoodRpKitLine"
		__kw_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		__kw_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UITheme.apply_label(__kw_line, true)
		__kw_line.add_theme_font_size_override(&"font_size", WANTED_FONT - 2)
		__kw_line.add_theme_color_override(&"font_color", __kw_color)
		__kw_line.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		__kw_line.add_theme_constant_override(&"outline_size", 6)
		__kw_line.anchor_left = 0.0
		__kw_line.anchor_right = 1.0
		__kw_line.anchor_top = 1.0
		__kw_line.anchor_bottom = 1.0
		__kw_line.offset_left = -80.0
		__kw_line.offset_right = 80.0
		__kw_line.offset_top = 4.0
		__kw_line.offset_bottom = 30.0
		wanted_meter.add_child(__kw_line)
	__kw_line.add_theme_color_override(&"font_color", __kw_color)
	__kw_line.text = String((__kw_kit as Object).call(&"wanted_line")) if (__kw_kit as Object).has_method(&"wanted_line") else ""
	__kw_line.visible = __kw_line.text != ""
	return true


## The wanted meter's title and colour for a kit level: shrunk to fit like _show_wanted_status; when even 12 px does
## not fit, the meter is widened both ways (its old width kept in meta, put back by __hood_rp_kit_unwiden).
func __hood_rp_kit_title(title: String, color: Color) -> void:
	if _wanted_marks != null:
		_wanted_marks.color = color
		_wanted_marks.queue_redraw()
	if wanted_label == null:
		return
	wanted_label.text = title
	wanted_label.add_theme_color_override(&"font_color", color)
	var px := WANTED_FONT
	var font := wanted_label.get_theme_font(&"font")
	var room := wanted_meter.size.x - 12.0
	while font != null and px > 12 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	wanted_label.add_theme_font_size_override(&"font_size", px)
	var need := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 12.0 if font != null else 0.0
	if need > wanted_meter.size.x:
		if not wanted_meter.has_meta(&"hood_rp_kit_w0"):
			wanted_meter.set_meta(&"hood_rp_kit_w0", [wanted_meter.custom_minimum_size, wanted_meter.grow_horizontal])
		wanted_meter.grow_horizontal = Control.GROW_DIRECTION_BOTH
		wanted_meter.custom_minimum_size.x = need


func __hood_rp_kit_unwiden() -> void:
	if wanted_meter == null or not wanted_meter.has_meta(&"hood_rp_kit_w0"):
		return
	var was: Array = wanted_meter.get_meta(&"hood_rp_kit_w0")
	wanted_meter.remove_meta(&"hood_rp_kit_w0")
	wanted_meter.custom_minimum_size = was[0]
	wanted_meter.grow_horizontal = was[1]
