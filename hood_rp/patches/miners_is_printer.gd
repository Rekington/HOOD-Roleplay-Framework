## HOOD RP (hood_rp mod.json, crypto): a crypto miner (hood_rp_miner_*, parts/miners.gd) is a printer to the game, so
## the build ghost mounts it in a printer rack and the rack shows it. The server decides the rest
## (hood_rp_server modules/crypto.gd). MIT License, Copyright (c) 2026 Rekington.
if String(id).begins_with("hood_rp_miner_"):
	return true
