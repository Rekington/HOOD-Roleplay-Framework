

## HOOD RP (hood_rp mod.json, J80 built tilt): the build hint's rotate row names the tilt key, or the tilt now, for a
## piece that may tilt (parts/build_tilt.gd); "Rotate" otherwise, as the game.
func __hood_rp_tilt_rotate_label() -> String:
	var t: Variant = Engine.get_meta(&"hood_rp_build_tilt") if Engine.has_meta(&"hood_rp_build_tilt") else null
	if t is Object and is_instance_valid(t) and _build_item != null:
		return String((t as Object).call(&"rotate_label", _build_item))
	return "Rotate"
