## MIT, by Rekington.
## HOOD RP (hood_rp mod.json): a Managed Home Hub, Managed Router or Managed Switch that goes in the cart says that it has to be set up
## by hand (parts/net_items.gd). Only a line on the screen: what is bought and paid is the game's own.
var __rpnm = Engine.get_meta(&"hood_rp_net_items") if Engine.has_meta(&"hood_rp_net_items") else null
if __rpnm != null and is_instance_valid(__rpnm) and not _is_sell_tab():
	__rpnm.warn_managed(item_id)
