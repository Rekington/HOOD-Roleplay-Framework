var __rpn = Engine.get_meta(&"hood_rp_alerts") if Engine.has_meta(&"hood_rp_alerts") else null
if __rpn != null and is_instance_valid(__rpn):
	__rpn.from_toast(text, int(kind))
