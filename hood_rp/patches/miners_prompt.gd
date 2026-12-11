## HOOD RP (hood_rp mod.json, crypto): a crypto miner's look prompt from parts/miners.gd prompt_of: Hold, Collect while
## its tray holds coins, and "Press [C] to change coin mining. Head to the Lucky 14 to check the value of your coin."
## with the coin key as the game's keycap. Copyright (c) 2026 Rekington.
var __rpc_mp = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
if __rpc_mp != null and is_instance_valid(__rpc_mp) and String(item_id).begins_with("hood_rp_miner_"):
	return String(__rpc_mp.prompt_of(self, player))
