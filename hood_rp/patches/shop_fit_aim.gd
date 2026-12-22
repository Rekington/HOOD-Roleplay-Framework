## HOOD RP (hood_rp mod.json, build_controller.gd _placed_from_hit): in a shop you may fit out, build mode only picks up and
## takes down what goes in a shop (parts/shop_fit.gd); the rest belongs to the shop. The server refuses it anyway. MIT, by Rekington.
if collider != null and Engine.has_meta(&"hood_rp_shop_fit_here"):
	var __rpsh: Node = BuildController.placed_root(collider)
	if __rpsh != null and not (Engine.get_meta(&"hood_rp_shop_fit_here") as Array).has(String(__rpsh.get_meta(&"prop_item_id", ""))):
		return null
