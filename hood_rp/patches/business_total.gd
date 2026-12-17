## HOOD RP (hood_rp mod.json, stores.gd checkout_total; it runs on the server too): "Buy Items [$total]" in a shop a player
## runs is at the owner's prices. By Rekington. All rights reserved (private test build, see LICENSE).
if owned(id) and has_method(&"__hood_rp_unit_price"):
	var __rpbo := {"count": 0, "value": 0}
	for __rpbo_p: ItemPickup in _checkout_pickups(id, player):
		__rpbo["count"] += __rpbo_p.count
		__rpbo["value"] += int(call(&"__hood_rp_unit_price", id, __rpbo_p.item_id)) * __rpbo_p.count
	if player != null and player.inventory != null:
		var __rpbo_price := func(__rpbo_item: StringName) -> int:
			return int(call(&"__hood_rp_unit_price", id, __rpbo_item))
		var __rpbo_row: Dictionary = player.inventory.unpaid_totals(__rpbo_price).get(String(id), {})
		__rpbo["count"] += int(__rpbo_row.get("count", 0))
		__rpbo["value"] += int(__rpbo_row.get("value", 0))
	return __rpbo
