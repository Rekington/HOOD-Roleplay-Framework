var __rpn = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpn != null and is_instance_valid(__rpn) and __rpn.active and _phase == &"amount" and _job == &"deposit":
	UIManager.toast("The bank is closed on this server. Keep your cash on you or in your vault at the bank.", UIManager.ToastKind.WARN)
	_show_home()
	return
