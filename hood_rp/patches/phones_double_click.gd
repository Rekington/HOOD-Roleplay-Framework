var __rpd = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
if __rpd != null and is_instance_valid(__rpd) and _player != null and not _storage_mode() and __rpd.open_slot(index):
	return
