## HOOD RP (hood_rp mod.json, crypto): a crypto miner's status line ("Mining KastelKoin", "Tray full", "Needs Power")
## from parts/miners.gd, in place of the printer's cash day cap. MIT License, Copyright (c) 2026 Rekington.
var __rpc_ms = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
if __rpc_ms != null and is_instance_valid(__rpc_ms) and String(item_id).begins_with("hood_rp_miner_"):
	return String(__rpc_ms.status_of(self))
