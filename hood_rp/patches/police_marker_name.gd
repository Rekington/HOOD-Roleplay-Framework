var __rp_mk = Engine.get_meta(&"hood_rp_marker_names") if Engine.has_meta(&"hood_rp_marker_names") else null
if __rp_mk is Dictionary and (__rp_mk as Dictionary).has(peer):
	return String((__rp_mk as Dictionary)[peer])
