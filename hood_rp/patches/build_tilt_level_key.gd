## HOOD RP (hood_rp mod.json, J80 built tilt): N + the game's rotate key (R) sets the build ghost level again.
if _is_local and UIManager.gameplay_has_focus() and event.is_action_pressed(&"build_rotate") and is_previewing():
	var __rptk_t := __hood_rp_tilt()
	if __rptk_t != null and bool(__rptk_t.call(&"level_key", _item)):
		get_viewport().set_input_as_handled()
		return
