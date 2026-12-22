extends Node
## Tester checks for the chat commands (J84: server modules/chat_commands.gd, docs/chat_commands.md), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS, normal mode, in game with RP on; the tester is no staff member then):
##   chatcmd_engine    the server's scratch checks: the word and the rest, who may use what, /help for a player and for
##                     staff, what is logged (never the text), the counts, the real commands are all on the list.
##   chatcmd_unknown   an unknown command is answered to us with a toast, is in nobody's chat, and its logged row has the
##                     word and the length of the rest, not the rest.
##   chatcmd_help      /help lists /help and /report in our own chat; /help report explains it; /help with an unknown
##                     name is not recognized.

const CHECKS := ["chatcmd_engine", "chatcmd_unknown", "chatcmd_help"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WORD := "testerwave"
const WAIT := 10.0
const CHAT_GAP := 1.0   # the game takes a chat line every 0.4 s

var hood
var net: Node
var _on := false
var _results: Array[Dictionary] = []
var _toasts: Array[String] = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("chat_commands_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append(d))
	net.on("toast", func(d: Variant) -> void:
		if d is Dictionary:
			_toasts.append(String((d as Dictionary).get("text", ""))))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "chatcmd_engine":
		return await _check_engine()
	if _chat() == null:
		return _skip("no chat HUD here")
	if check == "chatcmd_unknown":
		return await _check_unknown()
	return await _check_help()


func _check_engine() -> Dictionary:
	var answer := await _ask()
	if answer.is_empty():
		return _fail("no chat_commands_selftest_result (modules/chat_commands.gd is not running)")
	var bad: Array[String] = []
	for r: Variant in answer.get("results", []):
		if r is Dictionary and not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	if (answer.get("results", []) as Array).is_empty():
		bad.append("no results")
	return _done(bad, "%d scratch checks" % (answer.get("results", []) as Array).size(), {})


func _check_unknown() -> Dictionary:
	var secret := "quiet%dplace" % Time.get_ticks_msec()
	var from := _toasts.size()
	await _wait(CHAT_GAP)
	UIManager.submit_player_chat("/%s %s" % [WORD, secret])
	var want := "/%s is not recognized. Type /help for the list." % WORD
	var bad: Array[String] = []
	if not await _until(func() -> bool: return _toasts.slice(from).has(want)):
		bad.append("no toast '%s' (got %s)" % [want, str(_toasts.slice(from))])
	await _wait(CHAT_GAP)
	if not _lines_with(secret).is_empty():
		bad.append("the line was posted in the chat")
	var answer := await _ask()
	var row: Dictionary = answer.get("last", {})
	if String(row.get("command", "")) != WORD or int(row.get("rest_length", -1)) != secret.length() \
			or int(row.get("count", 0)) < 1:
		bad.append("the logged row is wrong: %s" % str(row))
	if JSON.stringify(row).contains(secret):
		bad.append("the logged row holds the text")
	var keys := row.keys()
	keys.sort()
	if keys != ["account", "command", "count", "rest_length"]:
		bad.append("the logged row has other fields: %s" % str(keys))
	return _done(bad, "answered to us alone; the row has the word, the length and the count", {"count": row.get("count", 0)})


func _check_help() -> Dictionary:
	var answer := await _ask()
	var lines: Array = answer.get("help", [])
	var bad: Array[String] = []
	if lines.is_empty():
		return _fail("the server gave no /help lines")
	await _wait(CHAT_GAP)
	UIManager.submit_player_chat("/help")
	if not await _until(func() -> bool: return lines.all(func(l: Variant) -> bool: return not _lines_with("Help: " + String(l)).is_empty())):
		bad.append("/help did not write all its lines in our chat")
	for want: String in ["/help", "/report "]:
		if not lines.any(func(l: Variant) -> bool: return String(l).begins_with(want)):
			bad.append("/help doesn't list %s" % want)
	await _wait(CHAT_GAP)
	UIManager.submit_player_chat("/help report")
	if not await _until(func() -> bool: return not _lines_with("Help: Type /report").is_empty()):
		bad.append("/help report did not explain it")
	var from := _toasts.size()
	await _wait(CHAT_GAP)
	UIManager.submit_player_chat("/help " + WORD)
	if not await _until(func() -> bool: return _toasts.slice(from).has("/%s is not recognized. Type /help for the list." % WORD)):
		bad.append("/help with an unknown name is not answered")
	return _done(bad, "%d commands listed, one explained" % lines.size(), {"help": lines})


# ------------------------------------------------------------------ helpers

## Asks for the scratch checks ({} when nothing comes). The server takes one per 3 s.
func _ask() -> Dictionary:
	await _wait(3.2)
	var from := _results.size()
	net.request("chat_commands_selftest", {})
	if not await _until(func() -> bool: return _results.size() > from):
		return {}
	return _results.back()


func _chat() -> Object:
	var chat: Variant = UIManager.get(&"_chat") if UIManager != null else null
	return chat as Object if chat is Object and is_instance_valid(chat) else null


func _lines_with(part: String) -> Array:
	var out: Array = []
	var chat := _chat()
	if chat == null:
		return out
	for text: String in chat.get(&"_line_texts"):
		if text.contains(part):
			out.append(text)
	return out


func _until(done: Callable) -> bool:
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < end:
		if bool(done.call()):
			return true
		await _wait(0.1)
	return false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _done(bad: Array[String], good: String, data: Dictionary) -> Dictionary:
	return _pass(good, data) if bad.is_empty() else _fail("; ".join(bad), data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
