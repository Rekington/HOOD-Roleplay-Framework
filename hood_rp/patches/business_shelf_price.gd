## HOOD RP (hood_rp mod.json, store_shelf.gd price_of; it runs on the server too): a shelf in a shop a player runs shows the
## owner's price. MIT, by Rekington.
if business != &"" and Stores.owned(business) and Stores.has_method(&"__hood_rp_unit_price"):
	return int(Stores.call(&"__hood_rp_unit_price", business, id))
