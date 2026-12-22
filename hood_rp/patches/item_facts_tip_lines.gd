## HOOD RP (hood_rp mod.json, item facts): HOOD RP's lines for the item (green facts, red when illegal), from
## parts/item_facts.gd, put in before the tooltip sizes itself. MIT License, Copyright (c) 2026 Rekington.
var __rpif = Engine.get_meta(&"hood_rp_item_facts") if Engine.has_meta(&"hood_rp_item_facts") else null
if __rpif != null and is_instance_valid(__rpif):
	__rpif.decorate(self)
