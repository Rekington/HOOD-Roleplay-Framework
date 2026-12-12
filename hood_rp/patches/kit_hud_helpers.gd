

## HOOD RP kit (hood_rp mod.json; views/kit.gd, docs/kit.md). Copyright (c) 2026 Rekington.
## While Engine meta hood_rp_kit says you are kitted, the game's own wanted meter shows WANTED, full and red, for as
## long as it lasts, and one line under it (same title font and red as the meter, outlined) says how long until you
## may put your gear away. Otherwise false, and the game's own police HUD runs as always (the line hides).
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
		return false
	_update_cuff_meter(0.0)
	_show_wanted_status(&"wanted")
	if not wanted_meter.visible:
		wanted_meter.visible = true
		_pop_wanted()
		Sfx.play_ui(&"destroy", -18.0)
	if wanted_fill != null:
		wanted_fill.anchor_right = 1.0
		wanted_fill.offset_right = -1.0
		wanted_fill.color = WANTED_TEXT
	if __kw_line == null:
		__kw_line = Label.new()
		__kw_line.name = "HoodRpKitLine"
		__kw_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		__kw_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UITheme.apply_label(__kw_line, true)
		__kw_line.add_theme_font_size_override(&"font_size", WANTED_FONT - 2)
		__kw_line.add_theme_color_override(&"font_color", WANTED_TEXT)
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
	__kw_line.text = String((__kw_kit as Object).call(&"wanted_line")) if (__kw_kit as Object).has_method(&"wanted_line") else ""
	__kw_line.visible = __kw_line.text != ""
	return true
