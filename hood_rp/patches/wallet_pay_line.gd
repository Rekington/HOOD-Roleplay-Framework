## HOOD RP (hood_rp mod.json, crypto): the pay line names the wallet that pays. MIT License, Copyright (c) 2026 Rekington.
var __hwc = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
if __hwc != null and is_instance_valid(__hwc) and __hwc.pays(player):
	_show(true, __hwc.line_text(amount), UITheme.MONEY if amount <= __hwc.worth() else UITheme.ERROR)
	return
