## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, shelf_socket.gd _product_parts): the game shows every thing that can be placed as a cardboard box with a
## picture. Our network boxes and the Desk Printer have no picture on theirs, so on a shelf they stand there as they are. Client only:
## how many a shelf holds is the server's word. The printer racks and the computer stay boxed.
if String(id).begins_with("hood_rp_net_"):
	var __rpsl_item := item_data(id)
	var __rpsl_model: Node3D = Placeholder.meshes_of(__rpsl_item.placeable_scene) if __rpsl_item != null and __rpsl_item.placeable_scene != null else null
	if __rpsl_model != null:
		var __rpsl_parts := _parts_of(__rpsl_model)
		__rpsl_model.free()
		if not __rpsl_parts.is_empty():
			return __rpsl_parts
