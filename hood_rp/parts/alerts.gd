extends Node
## Alerts (2026-12-07): the one way every RP system warns or notifies a player, so all alerts look and sound the
## same. The server sends `alert` {id, text, kind, sound} (hood_rp_server main.gd `alert`); this shows the game's
## own toast and plays one of the game's own UI sounds. No sounds or looks of our own.
##
## Game parts used: hood.ui.toast (loader api/ui.gd -> UIManager toasts) and Sfx.play_ui(id) (autoload/sfx.gd),
## which plays nothing for an id it doesn't know.

## Game UI sound ids an alert may ask for (autoload/sfx.gd). Anything else is ignored, so a server can't make a
## client play arbitrary sounds.
const SOUNDS := [&"ui_error", &"ui_open", &"ui_close", &"ui_click", &"phone_ring", &"phone_dial", &"objective_done",
	&"purchase", &"money"]
## UIManager.ToastKind: INFO 0, GOOD 1, WARN 2, ERROR 3.
const KINDS := {"info": 0, "good": 1, "warn": 2, "bad": 3}
## Seconds the same alert id is not repeated, so a burst of the same warning shows once.
const SAME_ID_GAP := 2.0
## Chat copy of a pop up (chat_line): the system mark in front, and the seconds the same line is not written again.
const CHAT_MARK := "[Notice] "
const CHAT_SAME_GAP := 6.0

var hood
var net: Node
var _last := {}   # alert id -> Time.get_ticks_msec()
var _chat_last := {}   # chat line text -> Time.get_ticks_msec()


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.on("alert", _on_alert)
	Engine.set_meta(&"hood_rp_alerts", self)   # views/texts.gd and net.gd write their pop ups to the chat through chat_line


## J10: a pop up is also kept as a line in the game's chat (Enter, then scroll back), local to this player only: it is
## posted straight into this client's HudChat (UIManager's registered chat, autoload/ui_manager.gd register_chat,
## ui/hud_chat.gd post), never sent to the server or other players. Drawn in the game's info/good/warn/error colours
## (a player's own line is white) and starts with CHAT_MARK, so it reads as a system line. The same line is not
## written twice within CHAT_SAME_GAP seconds. `kind` is the UIManager.ToastKind number: 0 info, 1 good, 2 warn, 3 error.
## Returns true when a line was written.
func chat_line(text: String, kind: int = 0) -> bool:
	var line := text.strip_edges()
	if line == "":
		return false
	var now := Time.get_ticks_msec()
	if now - int(_chat_last.get(line, -100000)) < int(CHAT_SAME_GAP * 1000.0):
		return false
	var chat: Variant = UIManager.get(&"_chat") if UIManager != null else null
	if chat == null or not is_instance_valid(chat) or not chat.has_method(&"post"):
		return false
	_chat_last[line] = now
	if _chat_last.size() > 64:
		for k: Variant in _chat_last.keys():
			if now - int(_chat_last[k]) >= int(CHAT_SAME_GAP * 1000.0):
				_chat_last.erase(k)
	chat.call(&"post", CHAT_MARK + line, clampi(kind, 0, 3) + 1)   # HudChat.Kind: CHAT 0, INFO 1, GOOD 2, WARN 3, ERROR 4
	return true


func _on_alert(data: Variant) -> void:
	if not data is Dictionary:
		return
	var id := String((data as Dictionary).get("id", ""))
	var now := Time.get_ticks_msec()
	if id != "" and now - int(_last.get(id, -100000)) < int(SAME_ID_GAP * 1000.0):
		return
	_last[id] = now
	var text := String((data as Dictionary).get("text", ""))
	var police: Object = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	if id.begins_with("police.") and police != null and is_instance_valid(police) and police.hold_alert(text,
			int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)), String((data as Dictionary).get("sound", ""))):
		chat_line(text, int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)))
		hood.log_info("alert %s held for the phone check: %s" % [id, text], "hood_rp")
		return   # views/police.gd shows it (and plays its sound) once the phone check ends
	if text != "":
		hood.ui.toast(text, int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)))
		chat_line(text, int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)))
	var sound := StringName(String((data as Dictionary).get("sound", "")))
	if sound != &"" and SOUNDS.has(sound) and Sfx != null:
		Sfx.play_ui(sound)
	hood.log_info("alert %s: %s" % [id, text], "hood_rp")
