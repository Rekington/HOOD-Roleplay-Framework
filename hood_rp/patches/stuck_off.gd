var __rpn_stuck = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpn_stuck != null and is_instance_valid(__rpn_stuck) and __rpn_stuck.active:
	return "I'm Stuck is off on this server. Use /report in chat if you're really stuck."
