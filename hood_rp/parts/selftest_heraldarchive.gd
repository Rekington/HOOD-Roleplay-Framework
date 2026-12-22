extends Node
## Tester checks for the Herald's memory, archive, corrections and copies (row 10; server hood_rp_server
## modules/herald_archive.gd, data/herald_memory.gd, data/herald_archive.gd, data/herald_corrections.gd,
## data/herald_archive_checks.gd; client views/newspaper.gd layout), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is printed or saved.
##
## Checks:
##   harch_engine  herald_archive_selftest: the server's own checks all pass (snapshot_safe, memory_safe,
##                 archive_layers, archive_files, archive_search, corrections, correction_types, correction_rebuild,
##                 health, circulation, archive_quiet).
##   harch_box     a made up edition with a Corrections box and the pointer on the front, drawn by views/newspaper.gd
##                 layout(): the box's title and notice are on the page, after the news and before the letters.

const CHECKS := ["harch_engine", "harch_box"]
const ENGINE_CHECKS := ["snapshot_safe", "memory_safe", "archive_layers", "archive_files", "archive_search", "corrections",
	"correction_types", "correction_rebuild", "health", "circulation", "archive_quiet"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_newspaper"
const WAIT := 20.0
const NOTICE := "In edition No. 12 the Herald said \"Save-Rite Market robbed\". Save-Rite Market was robbed twice."

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("herald_archive_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"harch_engine":
			return await _check_engine()
		"harch_box":
			return _check_box()
	return _done(["no such check"], "")


func _check_engine() -> Dictionary:
	_engine.clear()
	if not net.request("herald_archive_selftest", {}):
		return _done(["RP is not active"], "")
	var waited := 0.0
	while _engine.is_empty() and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.is_empty():
		return _done(["no answer within %.0f s" % WAIT], "")
	var answer: Dictionary = _engine.back()
	var bad: Array = []
	var seen: Array = []
	for r: Variant in answer.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [(r as Dictionary).get("name"), (r as Dictionary).get("detail")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks, herald_archive %s, herald_corrections %s" % [seen.size(),
		"on" if bool(answer.get("on", false)) else "off", "on" if bool(answer.get("fixes", false)) else "off"])


func _made_up() -> Dictionary:
	return {"n": 13, "date": "2026-12-21", "from": "2026-12-20", "quiet": false, "sections": [
		{"id": "front", "title": "Front page", "articles": [
			{"story": "robbery-40", "head": "Quay Grocery robbed", "body": ["Quay Grocery was robbed once."]},
			{"story": "correction-front-1", "head": "A correction", "body": ["A correction to No. 12 is in this edition."]}]},
		{"id": "police", "title": "Police beat", "articles": [
			{"story": "arrests:13", "head": "Two arrests", "body": ["Two arrests were made, for robbing a shop."]}]},
		{"id": "corrections", "title": "Corrections", "articles": [
			{"story": "correction-1", "head": "For the record", "body": [NOTICE],
				"corrects": {"n": 12, "weekly": false, "story": "robbery-12", "action": "correct", "notice": 1}}]},
		{"id": "letters", "title": "Letters to the editor", "articles": [
			{"story": "letter-3", "head": "Mind the lamps", "body": ["The lamps are out again."], "label": "READER'S LETTER"}]}],
		"market": [], "figures": [], "weather": ""}


func _check_box() -> Dictionary:
	var view: Variant = Engine.get_meta(WINDOW) if Engine.has_meta(WINDOW) else null
	if view == null:
		return _done(["views/newspaper.gd is not there"], "")
	var pages: Array = view.layout(_made_up(), "2026-12-21 08:00")
	var paper := Rect2(Vector2.ZERO, view.PAGE)
	var order: Array = []
	var bad: Array = []
	for page: Variant in pages:
		for item: Variant in page:
			if not item is Dictionary or not (item as Dictionary).has("text"):
				continue
			var text := String(item["text"])
			var font: Font = item["font"]
			var tall: float = font.get_multiline_string_size(text, item["align"], item["width"], item["size"]).y
			if text in ["CORRECTIONS", NOTICE, "A correction to No. 12 is in this edition.", "LETTERS TO THE EDITOR"]:
				order.append(text)
				if not paper.encloses(Rect2(item["at"], Vector2(item["width"], tall))):
					bad.append("'%s' is off the page" % text.left(30))
	var want := ["A correction to No. 12 is in this edition.", "CORRECTIONS", NOTICE, "LETTERS TO THE EDITOR"]
	if order != want:
		bad.append("printed in the order %s" % str(order.map(func(t: Variant) -> String: return String(t).left(20))))
	return _done(bad, "the pointer on the front, the box after the news and before the letters, on the page")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
