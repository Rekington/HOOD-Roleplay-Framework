## HOOD RP (hood_rp mod.json, parts/talk_menu.gd): the replies this window draws now. MIT License, Copyright (c) 2026 Rekington.
var __htm = Engine.get_meta(&"hood_rp_talk_menu") if Engine.has_meta(&"hood_rp_talk_menu") else null
if __htm != null and is_instance_valid(__htm):
	options = __htm.arrange(self, options)
