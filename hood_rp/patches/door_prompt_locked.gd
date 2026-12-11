var __rpn = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpn != null and is_instance_valid(__rpn) and not is_open and __rpn.door_lock_state(self) == "locked" and (__rpn.door_is_mine(self) or not _inside_property(player if player != null else _local_player())):
	return "Locked"
