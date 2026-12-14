var __rpb = Engine.get_meta(&"hood_rp_place_readout") if Engine.has_meta(&"hood_rp_place_readout") else null
if __rpb != null and is_instance_valid(__rpb) and __rpb._active() and text.begins_with("Build mode works in your own place"):
	text = "Rent a place in the Leases app (Q)"
	Engine.set_meta(&"hood_rp_build_prompt", text)
