## HOOD RP (hood_rp mod.json, home network): with a Network Cable in hand the game's wiring aims at nothing, so a rack's
## power inlet never takes it for a power cable. Our own clicks: parts/net_world.gd. MIT License, Copyright (c) 2026
## Rekington.
if player != null and not is_linking() and String(player.get("held_item_id")) == "hood_rp_net_cable":
	return null
