## HOOD RP (hood_rp mod.json, crypto): double-clicking a wallet in your pockets opens it. MIT License, Copyright (c) 2026 Rekington.
var __hwc = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
if __hwc != null and is_instance_valid(__hwc) and _player != null and not _storage_mode() and __hwc.open_slot(index):
	return
