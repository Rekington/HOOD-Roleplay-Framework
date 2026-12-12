

## HOOD RP kit (hood_rp mod.json; server hood_rp_server modules/kit.gd, client views/kit.gd, docs/kit.md). All rights reserved
## License, Copyright (c) 2026 Rekington. Civilian mode: illegal gear rides in the pockets but is stowed. The server
## (and, for your own player, your client) puts meta hood_rp_stow {"<slot>": "<item id>"} on the player; with none
## set (no RP server, kitted, nothing illegal) every helper gives the game's own answer.

## The selected hotbar slot holds stowed gear: is_weapon_holstered() says true (kit_holstered.gd), so nothing can be
## drawn, shot, swung, thrown or used from it and the hands stay empty.
func __hood_rp_kit_hid() -> bool:
	if inventory == null or not has_meta(&"hood_rp_stow"):
		return false
	var __kit_m: Variant = get_meta(&"hood_rp_stow")
	if not __kit_m is Dictionary or (__kit_m as Dictionary).is_empty():
		return false
	var __kit_id := inventory.selected_item_id()
	return __kit_id != &"" and String((__kit_m as Dictionary).get(str(inventory.selected_index), "")) == String(__kit_id)


## The guns drawn on the body (net_stowed, the rifle on the back and pistol on the hip) minus stowed gear guns
## (meta hood_rp_stow_hide {"<item id>": true}, server only: the hood_rp_server mod.json replace in
## _refresh_held_item calls this).
func __hood_rp_kit_shown(ids: String) -> String:
	if not has_meta(&"hood_rp_stow_hide"):
		return ids
	var __kit_h: Variant = get_meta(&"hood_rp_stow_hide")
	if not __kit_h is Dictionary or (__kit_h as Dictionary).is_empty():
		return ids
	var __kit_out := PackedStringArray()
	for __kit_one: String in ids.split(",", false):
		if not (__kit_h as Dictionary).has(__kit_one):
			__kit_out.append(__kit_one)
	return ",".join(__kit_out)
