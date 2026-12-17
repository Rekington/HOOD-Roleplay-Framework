extends Node
## Alerts (2026-12-07): the one way every RP system warns or notifies a player, so all alerts look and sound the
## same. The server sends `alert` {id, text, kind, sound} (hood_rp_server main.gd `alert`); this shows the game's
## own toast and plays one of the game's own UI sounds. No sounds or looks of our own.
##
## Notifications in the chat (B1, docs/chat_notes.md): every pop up, ours and the game's own, is also kept as a line in
## this player's chat, so Enter and the mouse wheel show what was missed. patches/chat_notes.gd calls `from_toast` at
## the top of UIManager.toast, the one function every pop up goes through. The line is put straight into this client's
## own chat box: nothing is sent, so no other player, server or Discord bridge can see it.
## - Quiet: CHAT_MARK in front, one size smaller than talk, its kind's colour faded towards grey, and it does not wake
##   the faded chat box (the pop up itself was already on the screen).
## - Repeats fold: the same text again moves its one line to the bottom with "(x2)", "(x3)" behind it.
## - Limit: at most NOTES_MAX lines, the oldest goes first. The game keeps 48 lines in all; a patch (mod.json,
##   hud_chat.gd MAX_LINES) makes room for ours on top, so the last TALK_LINES lines of talk are always kept.
##
## Game parts used: hood.ui.toast (loader api/ui.gd -> UIManager.toast) and Sfx.play_ui(id) (autoload/sfx.gd), which
## plays nothing for an id it doesn't know; UIManager._chat, gameplay_active, toast_color; HudChat _log, _scroll, _line_texts,
## _line_kinds, composing, _scroll_to_end, MAX_LINES (ui/hud_chat.gd); UIThemeClassic (font, colours).

## Game UI sound ids an alert may ask for (autoload/sfx.gd). Anything else is ignored, so a server can't make a
## client play arbitrary sounds.
const SOUNDS := [&"ui_error", &"ui_open", &"ui_close", &"ui_click", &"phone_ring", &"phone_dial", &"objective_done",
	&"purchase", &"money"]
## UIManager.ToastKind: INFO 0, GOOD 1, WARN 2, ERROR 3.
const KINDS := {"info": 0, "good": 1, "warn": 2, "bad": 3}
## Seconds the same alert id is not repeated, so a burst of the same warning shows once.
const SAME_ID_GAP := 2.0
const CHAT_MARK := "[Notice] "
## Milliseconds in which the same text is the same pop up arriving twice (the toast patch and a direct chat_line call,
## or one shown every frame): not counted as a repeat.
const ONE_POP_UP_MS := 700
const NOTES_MAX := 30        # notification lines kept
const NOTES_MIN := 12        # the same when the chat's own limit could not be raised (patch not live)
const TALK_LINES := 48       # the game's own chat length: kept free for talk and world events
const NOTE_CHARS := 240
const NOTE_WIDTH := 380.0    # HudChat WIDTH less the box's padding, as the game's own lines
const FADE_TO_GREY := 0.4
const NOTE_META := &"hood_rp_note"          # on our labels: the text without mark and count
const COUNT_META := &"hood_rp_note_count"

var hood
var net: Node
var _last := {}   # alert id -> Time.get_ticks_msec()
var _seen := {}   # chat line text -> Time.get_ticks_msec() it last came in
var _held := {}   # chat line text -> true: written already, its pop up comes later (a police phone check)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.on("alert", _on_alert)
	net.active_changed.connect(func(_on: bool) -> void:
		_seen.clear()
		_held.clear())
	Engine.set_meta(&"hood_rp_alerts", self)   # patches/chat_notes.gd, views/texts.gd and net.gd write through this


## Every pop up of the game and of ours (patches/chat_notes.gd, top of UIManager.toast). Only on an RP server and only
## in play: the title screen's pop ups are not a player's.
func from_toast(text: String, kind: int) -> void:
	if net == null or not net.active or not UIManager.gameplay_active:
		return
	if _held.erase(_clean(text)):
		return
	chat_line(text, kind)


## Writes `text` as a notification line in this player's own chat. `kind` is the UIManager.ToastKind number: 0 info,
## 1 good, 2 warn, 3 error. Returns true when a new line was written, false when it was folded into the line already
## there, was the same pop up again, or could not be written.
func chat_line(text: String, kind: int = 0) -> bool:
	var line := _clean(text)
	if line == "":
		return false
	var now := Time.get_ticks_msec()
	var before := int(_seen.get(line, -100000))
	var chat: Variant = UIManager.get(&"_chat") if UIManager != null else null
	if not is_instance_valid(chat) or not chat is Control:
		return false
	_seen[line] = now
	if _seen.size() > 64:
		for k: Variant in _seen.keys():
			if now - int(_seen[k]) >= ONE_POP_UP_MS:
				_seen.erase(k)
	if now - before < ONE_POP_UP_MS:
		return false
	return write_note(chat, line, kind)


## One notification into a chat box (the player's own; the tester passes a scratch one): folds a repeat, keeps the
## limits, and leaves the box's fade alone. True when a new line was written, false when folded or no room.
func write_note(chat: Control, line: String, kind: int) -> bool:
	var box: Variant = chat.get(&"_log")
	if not box is Control:
		return false
	var lines := box as Control
	var at_end := _at_end(chat)
	var count := 1
	for old: Node in _notes_in(lines):
		if String(old.get_meta(NOTE_META)) == line:
			count = int(old.get_meta(COUNT_META, 1)) + 1
			_drop(chat, lines, old)
			break
	var limit := _max_lines(chat)
	var notes := _notes_in(lines)
	while notes.size() >= clampi(limit - TALK_LINES, NOTES_MIN, NOTES_MAX):
		_drop(chat, lines, notes.pop_front())
	while lines.get_child_count() >= limit:
		if lines.get_child_count() - notes.size() > TALK_LINES:
			var oldest := lines.get_child(0)
			notes.erase(oldest)
			_drop(chat, lines, oldest)   # the game's own rule: the oldest line goes, and 48 of talk stay
		elif not notes.is_empty():
			_drop(chat, lines, notes.pop_front())
		else:
			return false   # full of talk: talk stays
	var shown := CHAT_MARK + line + (" (x%d)" % count if count > 1 else "")
	var label := _note_label(shown, kind)
	label.set_meta(NOTE_META, line)
	label.set_meta(COUNT_META, count)
	lines.add_child(label)
	var texts: PackedStringArray = chat.get(&"_line_texts")
	texts.append(shown)
	chat.set(&"_line_texts", texts)
	var kinds: Array = chat.get(&"_line_kinds")
	kinds.append(clampi(kind, 0, 3) + 1)   # HudChat.Kind: CHAT 0, INFO 1, GOOD 2, WARN 3, ERROR 4
	if at_end and chat.is_inside_tree() and chat.has_method(&"_scroll_to_end"):
		chat.call(&"_scroll_to_end")
	return count == 1


## The line itself: the game's chat line (hud_chat.gd post), one size smaller and faded towards grey.
func _note_label(shown: String, kind: int) -> Label:
	var label := Label.new()
	label.text = shown
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # translated already (_clean)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UIThemeClassic.font_body())
	label.add_theme_font_size_override("font_size", UIThemeClassic.FONT_SM)
	var tone: Color = UIManager.call(&"toast_color", clampi(kind, 0, 3), UIThemeClassic.TEXT)
	label.add_theme_color_override("font_color", tone.lerp(UIThemeClassic.TEXT_MUTED, FADE_TO_GREY))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", 3)
	label.custom_minimum_size.x = NOTE_WIDTH
	return label


## Our lines in a chat log, oldest first.
func _notes_in(lines: Control) -> Array:
	return lines.get_children().filter(func(n: Node) -> bool: return n.has_meta(NOTE_META))


## Takes one line out of the log, and out of the game's lists that run beside it.
func _drop(chat: Control, lines: Control, label: Node) -> void:
	var at := label.get_index()
	var texts: PackedStringArray = chat.get(&"_line_texts")
	var kinds: Array = chat.get(&"_line_kinds")
	if texts.size() == lines.get_child_count() and kinds.size() == texts.size():
		texts.remove_at(at)
		chat.set(&"_line_texts", texts)
		kinds.remove_at(at)
	lines.remove_child(label)
	label.queue_free()


## How many lines the chat keeps (its own MAX_LINES: 48, or 78 with our patch).
func _max_lines(chat: Control) -> int:
	var script: Variant = chat.get_script()
	if not script is Script:
		return TALK_LINES
	return maxi(1, int((script as Script).get_script_constant_map().get("MAX_LINES", TALK_LINES)))


## False while the player has the chat open and scrolled back: a new line then doesn't pull them to the bottom.
func _at_end(chat: Control) -> bool:
	var scroll: Variant = chat.get(&"_scroll")
	if not bool(chat.get(&"composing")) or not scroll is ScrollContainer:
		return true
	var bar := (scroll as ScrollContainer).get_v_scroll_bar()
	return bar == null or bar.value >= bar.max_value - bar.page - 4.0


## The text as the pop up shows it: translated, on one line, not endless.
func _clean(text: String) -> String:
	var line := String(tr(String(hood.t(text)))).replace("\n", " ").replace("\r", " ").strip_edges()
	return line if line.length() <= NOTE_CHARS else line.substr(0, NOTE_CHARS - 3) + "..."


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
		_held[_clean(text)] = true   # in the chat now; its pop up after the check is not a repeat
		hood.log_info("alert %s held for the phone check: %s" % [id, text], "hood_rp")
		return   # views/police.gd shows it (and plays its sound) once the phone check ends
	if text != "":
		hood.ui.toast(text, int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)))
		chat_line(text, int(KINDS.get(String((data as Dictionary).get("kind", "info")), 0)))
	var sound := StringName(String((data as Dictionary).get("sound", "")))
	if sound != &"" and SOUNDS.has(sound) and Sfx != null:
		Sfx.play_ui(sound)
	hood.log_info("alert %s: %s" % [id, text], "hood_rp")
