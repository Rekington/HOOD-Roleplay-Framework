## HOOD RP (hood_rp mod.json, crypto): "$40 KKN" where the game says "$40 card". MIT License, Copyright (c) 2026 Rekington.
var __hwc = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
if __hwc != null and is_instance_valid(__hwc) and __hwc.pays(player):
	return __hwc.price_text(amount) if amount > 0 and amount <= __hwc.worth() else ""
