## HOOD RP (hood_rp mod.json, crypto): a crypto miner's tray holds coins, not cash, so a rack's "Ready: $" readout
## counts printer shelves only. MIT License, Copyright (c) 2026 Rekington.
if not _slots.is_empty():
	var __rpc_cash := 0
	for __rpc_i in _slots.size():
		var __rpc_id := String(item_at(__rpc_i))
		if __rpc_id != "" and not __rpc_id.begins_with("hood_rp_miner_"):
			__rpc_cash += int(floor(pocket_at(__rpc_i)))
	return __rpc_cash
