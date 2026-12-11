var __rpp = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
if __rpp != null and window_id == &"phone" and is_instance_valid(__rpp) and not __rpp.may_open_phone():
	return
