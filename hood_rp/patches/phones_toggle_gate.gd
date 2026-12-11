var __rpp = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
if __rpp != null and is_instance_valid(__rpp) and not __rpp.phone_key():
	return
