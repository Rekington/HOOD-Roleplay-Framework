## HOOD RP (hood_rp mod.json, item facts): notes the item and its inventory row for parts/item_facts.gd before the
## tooltip fills in. MIT License, Copyright (c) 2026 Rekington.
var __rpif = Engine.get_meta(&"hood_rp_item_facts") if Engine.has_meta(&"hood_rp_item_facts") else null
if __rpif != null and is_instance_valid(__rpif):
	__rpif.note(item, amount, row)
