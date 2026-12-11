var __rpk = Engine.get_meta(&"hood_rp_door_key") if Engine.has_meta(&"hood_rp_door_key") else null
if __rpk != null and is_instance_valid(__rpk) and extra == "":
	extra = __rpk.hint_for(target_id)
