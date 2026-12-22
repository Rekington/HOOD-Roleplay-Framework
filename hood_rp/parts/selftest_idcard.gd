extends Node
## Tester checks for the ID card piece's licence card (J2b: showable licences; client views/id_card.gd, server
## modules/careers.gd licence_card and modules/characters.gd licence_show), run by parts/selftest.gd. MIT, by
## Rekington. Docs: docs/id_card.md "Licence card". Same shape as parts/selftest_npcexits.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Each check skips while the `careers` feature is off.
##
## Checks (CHECKS; idcard_licence_card and idcard_licence_window also in officer mode: police read the same card):
##   idcard_licence_card        licence_card_get answers licence_card {ok}: the name and card number are our own ID
##                              card's, the issuer is the bank, and every row is a legal licence (pistol, shotgun,
##                              rifle or <job>_1..3), never one of the illegal line (street_*, explosives, terror,
##                              safecracking); kind, level 1..3 and state (valid, suspended, revoked) are sane; at most
##                              one row per job and one for the weapon line. M29: a held LSSMD certificate is one row
##                              {id lssmd, kind certificate, level 0, state valid}.
##   idcard_licence_show_alone  licence_show {} with nobody near (the tester stands alone): the server answers with a
##                              toast, "Nobody is close enough to see your licences." or "You hold no licences to
##                              show.", and no licence_seen comes back to us.
##   idcard_licence_window      the card from idcard_licence_card opened as if shown to us ("Shown to you by
##                              Selftest"): the Licences window opens with every licence title, LEVEL n and the
##                              issuer on it, and no SHOW button; then it closes. M29: a certificate row is added to
##                              the drawn card: its title and CERTIFICATE are on it, with no LEVEL for it.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["idcard_licence_card", "idcard_licence_show_alone", "idcard_licence_window"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "careers"
const LEGAL_WEAPONS := ["pistol", "shotgun", "rifle"]
const ILLEGAL := ["street_pistol", "street_shotgun", "street_rifle", "explosives", "terror", "safecracking"]
const STATES := ["valid", "suspended", "revoked"]
const ISSUER := "First Midtown Bank"
const NOBODY := "Nobody is close enough to see your licences."
const NONE_HELD := "You hold no licences to show."
const LIC_WINDOW := &"hood_rp_licence_card"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _cards: Array = []       # every licence_card
var _seen: Array = []        # every licence_seen
var _toasts: Array = []      # every toast text


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("licence_card", func(d: Variant) -> void:
		if d is Dictionary:
			_cards.append((d as Dictionary).duplicate(true)))
	net.on("licence_seen", func(d: Variant) -> void:
		if d is Dictionary:
			_seen.append((d as Dictionary).duplicate(true)))
	net.on("toast", func(d: Variant) -> void:
		if d is Dictionary:
			_toasts.append(String((d as Dictionary).get("text", ""))))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("the careers feature is off on this server")
	match check:
		"idcard_licence_card":
			return await _check_card()
		"idcard_licence_show_alone":
			return await _check_show_alone()
		"idcard_licence_window":
			return await _check_window()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_card() -> Dictionary:
	var card := await _ask_card()
	if card.is_empty():
		return _fail("no licence_card answer to licence_card_get within %d s" % int(WAIT))
	if not bool(card.get("ok", false)):
		return _fail("licence_card refused: %s" % String(card.get("reason", "")), card)
	var view := _view()
	var mine: Variant = view.get(&"_mine") if view != null else null
	var holder: Dictionary = card.get("card", {}) if card.get("card") is Dictionary else {}
	var problems: Array = []
	if mine is Dictionary and not (mine as Dictionary).is_empty():
		for key: String in ["first", "last", "number"]:
			if String(holder.get(key, "")) != String((mine as Dictionary).get(key, "")):
				problems.append("%s is %s, our ID card says %s" % [key, holder.get(key, ""), (mine as Dictionary).get(key, "")])
	else:
		problems.append("our own ID card is not known to views/id_card.gd")
	if String(card.get("issuer", "")) != ISSUER:
		problems.append("issuer is '%s', want %s" % [card.get("issuer", ""), ISSUER])
	var rows: Array = card.get("licences", []) if card.get("licences") is Array else []
	var groups := {}
	for row: Variant in rows:
		if not row is Dictionary:
			problems.append("a row is not a dictionary")
			continue
		var id := String(row.get("id", ""))
		var kind := String(row.get("kind", ""))
		var level := int(row.get("level", 0))
		if ILLEGAL.has(id):
			problems.append("illegal licence %s on the card" % id)
			continue
		if kind == "certificate":   # M29: the LSSMD (server modules/lssmd.gd card_row)
			if id != "lssmd" or level != 0 or String(row.get("state", "")) != "valid" or String(row.get("title", "")) == "" \
					or groups.has("certificate"):
				problems.append("a certificate row reads %s" % str(row))
			groups["certificate"] = true
			continue
		var group := ""
		if LEGAL_WEAPONS.has(id):
			group = "weapons"
			if kind != "weapon":
				problems.append("%s is kind %s, want weapon" % [id, kind])
		else:
			var parts := id.rsplit("_", true, 1)
			if parts.size() != 2 or not parts[1].is_valid_int() or kind != "job":
				problems.append("%s (kind %s) is no legal licence" % [id, kind])
				continue
			group = parts[0]
			if parts[1].to_int() != level:
				problems.append("%s says level %d" % [id, level])
		if level < 1 or level > 3:
			problems.append("%s has level %d" % [id, level])
		if not STATES.has(String(row.get("state", ""))):
			problems.append("%s has state %s" % [id, row.get("state", "")])
		if String(row.get("title", "")) == "":
			problems.append("%s has no title" % id)
		if groups.has(group):
			problems.append("two rows for %s" % group)
		groups[group] = true
	var data := {"card": card}
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), data)
	return _pass("%d licence(s) for %s %s, issued by %s" % [rows.size(), holder.get("first", "?"),
		holder.get("last", "?"), ISSUER], data)


func _check_show_alone() -> Dictionary:
	var seen_before := _seen.size()
	var from := _toasts.size()
	if not net.request("licence_show", {}):
		return _fail("licence_show could not be sent")
	var got := await _wait(func() -> bool: return _toasts.slice(from).any(
		func(t: String) -> bool: return t == NOBODY or t == NONE_HELD))
	var said := _toasts.slice(from)
	var data := {"toasts": said}
	if _seen.size() > seen_before:
		return _fail("licence_seen came back to the shower", data)
	if not got:
		return _fail("no '%s' or '%s' toast within %d s" % [NOBODY, NONE_HELD, int(WAIT)], data)
	return _pass("answered: %s" % ", ".join(PackedStringArray(said)), data)


func _check_window() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/id_card.gd is not loaded (no hood_rp_id_card meta)")
	var card: Dictionary = {}
	if _cards.is_empty():
		card = await _ask_card()
	else:
		card = _cards[-1]
	if card.is_empty() or not bool(card.get("ok", false)):
		return _fail("no licence card to draw", {"card": card})
	var shown := card.duplicate(true)
	shown["from_name"] = "Selftest"
	var lic: Array = shown.get("licences", []) if shown.get("licences") is Array else []
	if not lic.any(func(r: Variant) -> bool: return r is Dictionary and String((r as Dictionary).get("kind", "")) == "certificate"):
		lic.append({"id": "lssmd", "kind": "certificate", "level": 0, "title": "LSSMD certificate", "state": "valid"})   # M29
	shown["licences"] = lic
	view.call(&"_lic_open", shown, "Selftest")
	var opened := await _wait(func() -> bool: return _is_open())
	await get_tree().process_frame
	var box: Variant = view.get(&"_lic_box")
	var texts: Array = []
	var buttons: Array = []
	if box is Node and is_instance_valid(box):
		_collect(box, texts, buttons)
	hood.ui.close(LIC_WINDOW)
	var data := {"texts": texts, "buttons": buttons}
	if not opened:
		return _fail("the Licences window did not open", data)
	var problems: Array = []
	if not texts.has("Shown to you by Selftest"):
		problems.append("no 'Shown to you by Selftest' line")
	if not texts.has(ISSUER):
		problems.append("issuer %s not on the card" % ISSUER)
	for row: Variant in lic:
		if row is Dictionary:
			if not texts.has(String(row.get("title", ""))):
				problems.append("%s not on the card" % row.get("title", ""))
			if String(row.get("kind", "")) == "certificate":   # M29
				if not texts.has("CERTIFICATE") or texts.has("LEVEL 0"):
					problems.append("the certificate row has no CERTIFICATE caption, or a LEVEL")
				continue
			if not texts.has("LEVEL %d" % int(row.get("level", 0))):
				problems.append("LEVEL %d not on the card" % int(row.get("level", 0)))
	if buttons.has("SHOW"):
		problems.append("a SHOW button on a card shown to us")
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), data)
	return _pass("drawn: %d licence row(s) with a certificate, issuer, no SHOW" % lic.size(), data)


# ------------------------------------------------------------------ helpers

func _ask_card() -> Dictionary:
	var before := _cards.size()
	if not net.request("licence_card_get", {}):
		return {}
	if not await _wait(func() -> bool: return _cards.size() > before):
		return {}
	return _cards[-1]


func _view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_id_card") if Engine.has_meta(&"hood_rp_id_card") else null
	return v if v != null and is_instance_valid(v) else null


func _is_open() -> bool:
	var w = UIManager.find_window(LIC_WINDOW)
	return w != null and w.is_open


func _collect(node: Node, texts: Array, buttons: Array) -> void:
	if node is Button:
		buttons.append(String((node as Button).text))
	elif node is Label:
		texts.append(String((node as Label).text))
	for child: Node in node.get_children():
		_collect(child, texts, buttons)


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while not done.call() and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
