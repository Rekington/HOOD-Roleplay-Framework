## HOOD RP (hood_rp mod.json, coca growing): the crop comes back with the rest of the pot's state; an old save has
## none, so it is the game's weed. MIT, by Rekington.
if typeof(data) == TYPE_DICTIONARY:
	var __rp_crop: Variant = (data as Dictionary).get("hood_rp_crop", "")
	set(&"hood_rp_crop", __rp_crop if __rp_crop is String else "")
