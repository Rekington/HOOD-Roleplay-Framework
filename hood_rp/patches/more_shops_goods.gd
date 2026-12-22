## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, store_catalog.gd product_ids; it runs on the server too): what a kind of shop carries here is
## what its shopkeeper sells here: the hardware store the computers and networks, the gun shop its licensed list, the skate
## shop its boards, a street bar what its bartender pours (hook shop_goods, hood_rp_server modules/more_shops.gd). A client only needs the first and the last.
var __rpmg_kind := kind_of(business)
if __rpmg_kind == &"hardware" or __rpmg_kind == &"gunshop" or __rpmg_kind == &"skate" or __rpmg_kind == &"bar":
	var __rpmg_list: Variant = null
	var __rpmg_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpmg_rp != null:
		__rpmg_list = __rpmg_rp.hook(&"shop_goods", [__rpmg_kind])
	elif __rpmg_kind == &"hardware" and Engine.has_meta(&"hood_rp_net"):
		var __rpmg_net = Engine.get_meta(&"hood_rp_net")
		if is_instance_valid(__rpmg_net) and __rpmg_net.active:
			__rpmg_list = Array(Npc.HARDWARE_STOCK) + (__rpmg_net.shared("hardware_stock", []) as Array)
	if __rpmg_list == null and __rpmg_kind == &"skate":
		__rpmg_list = Npc.SKATE_STOCK
	if __rpmg_list == null and __rpmg_kind == &"bar":
		__rpmg_list = Npc.CASINO_BAR_STOCK
	if __rpmg_list is Array:
		var __rpmg_out: Array[StringName] = []
		for __rpmg_id: Variant in __rpmg_list:
			var __rpmg_name := StringName(String(__rpmg_id))
			if not __rpmg_out.has(__rpmg_name) and ItemDB.get_item(__rpmg_name) != null:
				__rpmg_out.append(__rpmg_name)
		return __rpmg_out
