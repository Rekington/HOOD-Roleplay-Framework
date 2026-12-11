## HOOD RP (hood_rp mod.json, crypto): a crypto miner has the size of the printer it is built from, so the rack shows
## that printer's model (parts/miners.gd greys it). MIT License, Copyright (c) 2026 Rekington.
if String(id).begins_with("hood_rp_miner_"):
	match String(id).trim_prefix("hood_rp_miner_"):
		"small":
			return SIZE_SMALL
		"medium":
			return SIZE_MEDIUM
		"large":
			return SIZE_LARGE
