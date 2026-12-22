## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, npc.gd price_of, last of the price patches so it is asked first; it runs on the server too): in
## a shop a player runs the window asks the owner's price, as the shelf and the till do (business_stores_helpers.gd).
if item != null and Turf != null and Stores.has_method(&"__hood_rp_unit_price"):
	var __rpsp_shop := Turf.shop_for_vendor(self)
	if __rpsp_shop != &"" and Stores.owned(__rpsp_shop):
		return Stores.__hood_rp_unit_price(__rpsp_shop, item.id)
