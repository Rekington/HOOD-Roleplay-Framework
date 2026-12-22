## HOOD RP (hood_rp mod.json, crypto): a short wallet says so. MIT License, Copyright (c) 2026 Rekington.
var __hwc = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
if __hwc != null and is_instance_valid(__hwc) and __hwc.pays(player):
	return __hwc.short_text(amount)
