## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, turf.gd shop_for_vendor; it runs on the server too): which of our four shops this shopkeeper
## keeps (shop_rows.gd shop_of). Any other: the game's own way.
if Engine.has_meta(&"hood_rp_shop_rows") and npc != null:
	var __rpmv: StringName = Engine.get_meta(&"hood_rp_shop_rows").shop_of(npc)
	if __rpmv != &"":
		return __rpmv
