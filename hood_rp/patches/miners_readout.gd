## HOOD RP (hood_rp mod.json, crypto): a crypto miner's readout shows the coins in its tray ("Mined: 0.1042 CHRM"),
## from parts/miners.gd, not dollars. MIT License, Copyright (c) 2026 Rekington.
var __rpc_mr = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
if __rpc_mr != null and is_instance_valid(__rpc_mr) and String(item_id).begins_with("hood_rp_miner_"):
	return String(__rpc_mr.readout_of(self))
