## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, shop_window.gd _tab_defs): the tabs of the hardware store's window, those with something on them.
if _vendor != null and is_instance_valid(_vendor) and _vendor.archetype == &"hardware_vendor" and Engine.has_meta(&"hood_rp_shop_rows"):
	return Engine.get_meta(&"hood_rp_shop_rows").tabs(_vendor.shop_catalog())
