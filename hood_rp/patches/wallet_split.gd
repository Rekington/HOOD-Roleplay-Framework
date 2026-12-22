## HOOD RP (hood_rp mod.json, crypto): all of the price is the wallet's. MIT License, Copyright (c) 2026 Rekington.
var __hwc = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
if __hwc != null and is_instance_valid(__hwc) and __hwc.pays(player):
	return {"cash": 0, "card": maxi(amount, 0), "ok": amount <= __hwc.worth()}
