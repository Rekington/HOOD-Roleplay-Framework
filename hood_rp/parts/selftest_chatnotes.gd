extends Node
## Tester checks for notifications in the chat (B1; parts/alerts.gd, patches/chat_notes.gd, docs/chat_notes.md), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_pawnbox.gd.
##
## Inert for players: it only answers run_check(), and only in a --hood-rp-selftest run.
##
## Checks:
##   chatnote_toast    a pop up shown through the game's own UIManager.toast (as the game's code does) is one marked
##                     line in this player's chat: the patch is live; the hud_chat.gd line limit patch is reported.
##   chatnote_fold     the same pop up again a second later: still one line, now "(x2)" and at the bottom.
##   chatnote_quiet    the line is smaller than a talk line and not white, and it does not wake the faded chat box.
##   chatnote_limits   on a scratch chat: 48 talk lines and 40 notifications keep all 48 talk lines and 30
##                     notifications; more talk still keeps the newest 48; the game's side lists stay in step.
##   chatnote_window   with the chat open the newest notification is visible, has a size and is inside the box and the
##                     screen.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["chatnote_toast", "chatnote_fold", "chatnote_quiet", "chatnote_limits", "chatnote_window"]
const SELFTEST_ARG := "--hood-rp-selftest="
const NOTE_META := &"hood_rp_note"


## A chat box with the game's fields and its line rule (hud_chat.gd post), never shown and never registered.
class ScratchChat extends Control:
	const MAX_LINES := 78
	var composing := false
	var _log := VBoxContainer.new()
	var _line_texts := PackedStringArray()
	var _line_kinds: Array[int] = []

	func _init() -> void:
		add_child(_log)

	func talk(text: String) -> void:
		while _log.get_child_count() >= MAX_LINES:
			var oldest := _log.get_child(0)
			_log.remove_child(oldest)
			oldest.free()
			_line_texts.remove_at(0)
			_line_kinds.remove_at(0)
		_log.add_child(Label.new())
		_line_texts.append(text)
		_line_kinds.append(0)


var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var notes: Object = Engine.get_meta(&"hood_rp_alerts") if Engine.has_meta(&"hood_rp_alerts") else null
	if notes == null or not is_instance_valid(notes) or not notes.has_method(&"write_note"):
		return _fail("parts/alerts.gd is not loaded")
	if check == "chatnote_limits":
		return _check_limits(notes)
	var chat: Variant = UIManager.get(&"_chat")
	if not is_instance_valid(chat) or not chat is Control or not UIManager.gameplay_active:
		return _skip("no chat HUD here")
	match check:
		"chatnote_toast":
			return await _check_toast(chat)
		"chatnote_fold":
			return await _check_fold(chat)
		"chatnote_quiet":
			return await _check_quiet(chat)
		"chatnote_window":
			return await _check_window(chat)
	return _fail("no chat note check named " + check)


func _check_toast(chat: Control) -> Dictionary:
	var line := _token("toast")
	UIManager.toast(line, UIManager.ToastKind.INFO)
	await _wait(0.1)
	var found := _lines_with(chat, line)
	var limit := int((chat.get_script() as Script).get_script_constant_map().get("MAX_LINES", 0))
	var data := {"lines": found, "chat_keeps": limit}
	if found.is_empty():
		return _fail("a game pop up left no chat line: patches/chat_notes.gd is not live on UIManager.toast", data)
	if found != ["[Notice] " + line]:
		return _fail("a game pop up is not one marked line", data)
	if limit != 78:
		return _fail("the chat still keeps %d lines, not 78: the hud_chat.gd patch is not live" % limit, data)
	return _pass("a game pop up is one marked chat line; the chat keeps %d lines" % limit, data)


func _check_fold(chat: Control) -> Dictionary:
	var line := _token("fold")
	UIManager.toast(line, UIManager.ToastKind.INFO)
	UIManager.toast(_token("between"), UIManager.ToastKind.INFO)
	await _wait(1.0)
	UIManager.toast(line, UIManager.ToastKind.INFO)
	await _wait(0.1)
	var found := _lines_with(chat, line)
	var texts: PackedStringArray = chat.get(&"_line_texts")
	var last := texts[texts.size() - 1] if not texts.is_empty() else ""
	var data := {"lines": found, "last": last}
	if found != ["[Notice] %s (x2)" % line]:
		return _fail("a repeat did not fold into one (x2) line", data)
	if not last.contains(line):
		return _fail("the folded line did not move to the bottom", data)
	return _pass("a repeat folds into one line with its count, at the bottom", data)


func _check_quiet(chat: Control) -> Dictionary:
	var idle_before := float(chat.get(&"_idle"))
	UIManager.toast(_token("quiet"), UIManager.ToastKind.INFO)
	var idle_after := float(chat.get(&"_idle"))
	var label := _newest(chat)
	if label == null:
		return _fail("no notification line in the chat")
	var size := label.get_theme_font_size("font_size")
	var tone := label.get_theme_color("font_color")
	var data := {"idle": [idle_before, idle_after], "font_size": size, "color": tone.to_html(false)}
	if size >= UIThemeClassic.FONT_SM + 1 or tone.get_luminance() > 0.8:
		return _fail("the notification line is as loud as talk", data)
	if idle_after < idle_before:
		return _fail("a notification woke the faded chat box", data)
	return _pass("the line is smaller and dimmer than talk and leaves the faded box alone", data)


func _check_limits(notes: Object) -> Dictionary:
	var chat := ScratchChat.new()
	for i in 48:
		chat.talk("talk %d" % i)
	for i in 40:
		notes.call(&"write_note", chat, "scratch note %d" % i, 0)
	var first := _counts(chat)
	for i in range(48, 60):
		chat.talk("talk %d" % i)
	notes.call(&"write_note", chat, "scratch note 39", 0)   # a repeat in a full log
	var kept := 0
	for i in range(12, 60):
		if chat._line_texts.has("talk %d" % i):
			kept += 1
	var second := _counts(chat)
	chat.free()
	var data := {"after_notes": first, "after_talk": second, "newest_48_talk_kept": kept}
	if int(first["talk"]) != 48 or int(first["notes"]) != 30:
		return _fail("48 talk lines and 40 notifications left %d and %d, want 48 and 30" % [first["talk"],
			first["notes"]], data)
	if kept != 48:
		return _fail("notifications pushed talk out: %d of the newest 48 lines left" % kept, data)
	if int(first["lists"]) != int(first["lines"]) or int(second["lists"]) != int(second["lines"]):
		return _fail("the chat's text list is out of step with its lines", data)
	return _pass("30 notifications at most, the newest 48 talk lines always stay", data)


func _check_window(chat: Control) -> Dictionary:
	if bool(chat.get(&"composing")) or not UIManager.can_open_chat():
		return _skip("the chat can't be opened right now")
	UIManager.toast(_token("window"), UIManager.ToastKind.WARN)
	chat.call(&"begin_compose")
	await _wait(0.4)
	var label := _newest(chat)
	var data := {}
	var problem := "no notification line in the chat"
	if label != null:
		var at := label.get_global_rect()
		data = {"rect": str(at), "box": str(chat.get_global_rect())}
		problem = ""
		if not label.is_visible_in_tree() or chat.modulate.a < 0.9:
			problem = "the notification line is not visible with the chat open"
		elif at.size.x <= 0.0 or at.size.y <= 0.0:
			problem = "the notification line has no size"
		elif not chat.get_global_rect().grow(2.0).encloses(at):
			problem = "the newest notification is outside the chat box"
		elif not chat.get_viewport_rect().encloses(at):
			problem = "the newest notification is off the screen"
	chat.call(&"cancel_compose")
	if problem != "":
		return _fail(problem, data)
	return _pass("with the chat open the newest notification is in view", data)


# ------------------------------------------------------------------ helpers

func _token(what: String) -> String:
	return "chat note check %s %d" % [what, Time.get_ticks_usec()]


func _lines_with(chat: Control, part: String) -> Array:
	var out: Array = []
	for text: String in chat.get(&"_line_texts"):
		if text.contains(part):
			out.append(text)
	return out


func _newest(chat: Control) -> Label:
	var lines: Node = chat.get(&"_log")
	for i in range(lines.get_child_count() - 1, -1, -1):
		if lines.get_child(i).has_meta(NOTE_META):
			return lines.get_child(i) as Label
	return null


func _counts(chat: ScratchChat) -> Dictionary:
	var notes := 0
	for label: Node in chat._log.get_children():
		if label.has_meta(NOTE_META):
			notes += 1
	var lines := chat._log.get_child_count()
	return {"notes": notes, "talk": lines - notes, "lines": lines, "lists": chat._line_texts.size()}


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
