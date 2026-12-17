

## HOOD RP (hood_rp mod.json, added to stores.gd; it runs on the server too). By Rekington. All rights reserved (private test build, see LICENSE). What one unit costs at a
## shop: the owner's price in a shop a player runs, the game's price anywhere else. The server asks modules/businesses.gd
## (hook shop_prices), a client reads the shared value `businesses`, so the shelf, the counter and the till agree.
func __hood_rp_unit_price(id: StringName, item: StringName) -> int:
	if id != &"" and owned(id):
		var rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
		var prices: Variant = null
		if rp != null:
			prices = rp.hook(&"shop_prices", [String(id)])
		elif Engine.has_meta(&"hood_rp_net"):
			var net = Engine.get_meta(&"hood_rp_net")
			if net != null and is_instance_valid(net) and net.active:
				var all: Variant = net.shared("businesses", {})
				var row: Variant = (all as Dictionary).get(String(id)) if all is Dictionary else null
				prices = (row as Dictionary).get("prices") if row is Dictionary else null
		if prices is Dictionary and (prices as Dictionary).has(String(item)):
			return int((prices as Dictionary)[String(item)])
	return StoreCatalog.unit_price(item)
