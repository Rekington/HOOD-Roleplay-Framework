## HOOD RP keys (hood_rp mod.json, parts/binds.gd, docs/keys.md). MIT License, Copyright (c) 2026 Rekington.
## Aim held or toggled: _update_gun_aim asks this instead of Input.is_action_pressed(&"alt_use_item"). For your own
## player with the HOOD RP keys loaded, binds.gd aim_held() answers (hold: the right mouse is down; toggle: on until
## the next press, off when the gun goes away). Anywhere else (the server, other players, no mod) the game's own.
func __hood_rp_aim_held() -> bool:
	var __aim_b: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if is_local and __aim_b is Object and is_instance_valid(__aim_b) and (__aim_b as Object).has_method(&"aim_held"):
		return bool((__aim_b as Object).call(&"aim_held"))
	return Input.is_action_pressed(&"alt_use_item")
