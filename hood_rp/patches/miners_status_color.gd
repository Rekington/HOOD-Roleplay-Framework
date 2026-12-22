## HOOD RP (hood_rp mod.json, crypto): a crypto miner's status colour: good while it runs, red without power (a miner
## has no cash day cap). MIT License, Copyright (c) 2026 Rekington.
if String(item_id).begins_with("hood_rp_miner_"):
	return UITheme.GOOD if is_running() else UITheme.ERROR
