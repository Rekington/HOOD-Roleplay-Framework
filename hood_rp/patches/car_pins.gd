var __rpcp = Engine.get_meta(&"hood_rp_car_pins") if Engine.has_meta(&"hood_rp_car_pins") else null
if __rpcp != null and is_instance_valid(__rpcp) and __rpcp.rules():
	return __rpcp.marks(tree, from, reach)
