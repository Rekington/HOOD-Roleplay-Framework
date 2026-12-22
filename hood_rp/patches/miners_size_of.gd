## HOOD RP (hood_rp mod.json, crypto): a crypto miner has the size of the printer it is built from, so the rack shows
## that printer's model (parts/miners.gd greys it). MIT License, Copyright (c) 2026 Rekington.
## A miner switched to another coin (hood_rp_miner_large_harbourium) keeps its size.
if String(id).begins_with("hood_rp_miner_"):
	match String(id).trim_prefix("hood_rp_miner_").get_slice("_", 0):
		"small":
			return SIZE_SMALL
		"medium":
			return SIZE_MEDIUM
		"large":
			return SIZE_LARGE
