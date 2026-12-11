var __rpd = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpd != null and is_instance_valid(__rpd) and __rpd.active and not _downed_in_heist:
	var __rpd_total: Variant = __rpd.shared("downed_seconds", 0.0)
	if (__rpd_total is float or __rpd_total is int) and float(__rpd_total) > 0.0:
		return clampf(_downed_left / float(__rpd_total), 0.0, 1.0)
