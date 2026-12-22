## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, turf.gd vendor_node; it runs on the server too): the shopkeepers of our four shops don't stand
## under the game's Vendors (shop_rows.gd keeper).
if Engine.has_meta(&"hood_rp_shop_rows"):
	var __rpmk = Engine.get_meta(&"hood_rp_shop_rows")
	if not __rpmk.row_of(String(id)).is_empty():
		return __rpmk.keeper(id)
