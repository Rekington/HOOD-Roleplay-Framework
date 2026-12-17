## HOOD RP (hood_rp mod.json, store_build_controller.gd _resolve_shop): B doesn't open Customize store in a shop another
## player runs; the server refuses it anyway. By Rekington. All rights reserved (private test build, see LICENSE).
var __rpbb = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpbb != null and is_instance_valid(__rpbb) and __rpbb.active:
	return &""
