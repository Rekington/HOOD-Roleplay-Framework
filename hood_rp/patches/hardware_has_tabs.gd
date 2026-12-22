## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, shop_window.gd _has_tabs): the hardware store's window has tabs (shop_rows.gd TABS).
if _vendor != null and is_instance_valid(_vendor) and _vendor.archetype == &"hardware_vendor" and Engine.has_meta(&"hood_rp_shop_rows") \
		and Engine.get_meta(&"hood_rp_shop_rows").tabbed():
	return true
