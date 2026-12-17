## HOOD RP (hood_rp mod.json, newspaper): double-clicking a Herald in your pockets opens it. Copyright (c) 2026 Rekington.
var __hnp = Engine.get_meta(&"hood_rp_newspaper") if Engine.has_meta(&"hood_rp_newspaper") else null
if __hnp != null and is_instance_valid(__hnp) and _player != null and not _storage_mode() and __hnp.open_slot(index):
	return
