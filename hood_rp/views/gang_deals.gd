extends Node
## The Rivals and History screens of Your Gang (docs/gangs.md "Pacts", "History"). They are screens of the Contacts app:
## views/contacts.gd owns the page, the header and Back, and asks this file for what is on them (MODES). Server:
## modules/gang_diplomacy.gd, switches `gang_pacts` and `gang_history`; with a switch off, or on another server, nothing
## of it shows. Every step is a tap of somebody who leads: offer, answer, and a question first (contacts.gd ask_sure).
##
## Requests: `gang_deals` {op, gang, kind, to, sure}, `gang_log` {}. Replies: `gang_deals` (the state, also pushed),
## `gang_deals_result` {ok, reason}, `gang_log`. The server decides everything.

const META := &"hood_rp_gang_deals"
const CONTACTS := &"hood_rp_contacts"
const PACTS := "gang_pacts"
const HISTORY := "gang_history"
## rivals, rivals_in (the gangs with one status), rival (one gang), rival_ask (a gang that wants to be in touch),
## rival_harbour (the Harbour Boys, switch `harbour_war`: only while the server sends `harbour`),
## gang_log, gang_log_in (one group of it).
const MODES := ["rivals", "rivals_in", "rival", "rival_ask", "rival_harbour", "gang_log", "gang_log_in"]
const LIST_MAX := 6        # more than this: categories first
const STATUSES := ["war", "allied", "truce", "neutral"]
const GROUPS := {"people": "Members", "jail": "Jail and bosses", "deals": "Pacts and war", "turf": "Turf"}
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const GOOD := Color(0.36, 0.86, 0.46)
const WARN := Color(0.98, 0.80, 0.16)
const BAD := Color(0.86, 0.33, 0.30)

var hood
var net: Node
var _Row: GDScript
var _state := {}       # the last gang_deals
var _log := {}         # the last gang_log
var _gang_id := ""     # whose the two above are
var _rival := ""       # rival, rival_ask: the gang's id
var _status_in := ""   # rivals_in
var _group := ""       # gang_log_in


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("gang_deals", _on_state)
	net.on("gang_deals_result", _on_result)
	net.on("gang_log", _on_log)
	net.active_changed.connect(func(_on: bool) -> void: _forget(""))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _forget(gang_id: String) -> void:
	_gang_id = gang_id
	_state = {}
	_log = {}


# ------------------------------------------------------------------ messages

## contacts.gd, at every gang_state: another gang, or none, and what we hold is not ours to show any more.
func gang_is(gang_id: String) -> void:
	if gang_id == _gang_id:
		return
	_forget(gang_id)
	if _hq() != null:
		_hq().gang_is(gang_id)
	if gang_id != "":
		ask_state()


func ask_state() -> void:
	if net.feature_on(PACTS):
		net.request("gang_deals", {"op": "state"})


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool((data as Dictionary).get("ok", false)) or _state.is_empty():
		_state = data
	_redraw(["gang", "number", "rivals", "rivals_in", "rival", "rival_ask", "rival_harbour"])


func _on_log(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool((data as Dictionary).get("ok", false)) or _log.is_empty():
		_log = data
	_redraw(["gang_log", "gang_log_in"])


func _on_result(data: Variant) -> void:
	var contacts := _contacts()
	if not data is Dictionary or contacts == null:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	var reason := String((data as Dictionary).get("reason", ""))
	hood.ui.toast(reason, 1 if ok else 2)
	var mode := String(contacts.get(&"_mode"))
	if not MODES.has(mode) and mode != "number":
		return   # they went on to another screen
	if ok and mode == "rival_ask":
		contacts.call(&"_go", "rivals")
	contacts.set(&"_confirm", "")
	contacts.set(&"_status", reason)
	contacts.call(&"_refresh")


func _ask(data: Dictionary) -> void:
	var contacts := _contacts()
	var sent: bool = net.request("gang_deals", data)
	contacts.set(&"_status", hood.t("Asking around...") if sent else hood.t("Not connected to an RP server."))
	contacts.call(&"_refresh", true)


func _redraw(modes: Array) -> void:
	var contacts := _contacts()
	if contacts != null and modes.has(String(contacts.get(&"_mode"))):
		contacts.call(&"_refresh")


# ------------------------------------------------------------------ for contacts.gd

## The rows this adds to the gang screen.
func gang_rows(contacts: Object, entry: Dictionary) -> void:
	var gang := _gang(contacts)
	if bool(gang.get("seized", false)):
		return
	var acting: Variant = gang.get("acting")
	if acting is Dictionary:
		var who := String((acting as Dictionary).get("name", ""))
		contacts.call(&"_line", entry, hood.t("Leads for now"),
			String(hood.t("%s (you)")) % who if bool((acting as Dictionary).get("me", false)) else who, WARN)
	if net.feature_on(PACTS):
		var waiting := _waiting()
		contacts.call(&"_line", entry, hood.t("Rivals"),
			String(hood.t("%d waiting")) % waiting if waiting > 0 else str(_rows("gangs").size()),
			WARN if waiting > 0 else WHITE, _open_rivals)
	if net.feature_on(HISTORY):
		contacts.call(&"_line", entry, hood.t("History"), "", WHITE, _open_log)
	if _hq() != null:
		_hq().gang_rows(contacts, entry)


## The row this adds to a phone number's file: only for whoever leads a gang. card: the front card it is on
## (views/front_cards.gd): the server then reaches that gang's boss, whoever the card names.
func number_rows(contacts: Object, entry: Dictionary, number: String, card := "") -> void:
	if not net.feature_on(PACTS) or not bool(_state.get("deal", false)) or not number.replace("-", "").is_valid_int():
		return
	for row: Dictionary in _rows("sent"):
		if String(row.get("number", "")) == number:
			contacts.call(&"_line", entry, hood.t("Introduction sent"), _left(int(row.get("left", 0))), GREY)
			return
	if card != "":
		_asks_first(contacts, entry, hood.t("Introduce your gang"), hood.t("Their boss sees your gang's name."),
			{"op": "introduce", "card": card})
		return
	_asks_first(contacts, entry, hood.t("Introduce your gang"),
		hood.t("If that number leads a gang, its boss sees your gang's name."),
		{"op": "introduce", "to": number})


func has_mode(mode: String) -> bool:
	return MODES.has(mode) or _hq_mode(mode)


## The Headquarters screens (views/gang_heists.gd) are drawn on this page too.
func _hq():
	var found: Variant = Engine.get_meta(&"hood_rp_gang_heists") if Engine.has_meta(&"hood_rp_gang_heists") else null
	return found if found is Object and is_instance_valid(found) else null


func _hq_mode(mode: String) -> bool:
	return _hq() != null and bool(_hq().has_mode(mode))


func title(mode: String) -> String:
	if _hq_mode(mode):
		return _hq().title(mode)
	match mode:
		"rivals_in":
			return _status_word(_status_in)
		"rival":
			return String(_find("gangs", "id", _rival).get("name", ""))
		"rival_ask":
			return String(_find("asks", "gang", _rival).get("name", ""))
		"rival_harbour":
			return hood.t("Harbour Boys")
		"gang_log":
			return hood.t("History")
		"gang_log_in":
			return _group_title(_group)
	return hood.t("Rivals")


## The screen Back goes to.
func back(mode: String) -> String:
	if _hq_mode(mode):
		return _hq().back(mode)
	match mode:
		"rivals", "gang_log":
			return "gang"
		"rival":
			return "rivals_in" if _status_in != "" and _drills() else "rivals"
		"gang_log_in":
			return "gang_log"
	return "rivals"


## The mode that can be shown instead of `mode`: one whose gang, offer or switch is gone falls back.
func settle(contacts: Object, mode: String) -> String:
	if _hq_mode(mode):
		return _hq().settle(contacts, mode)
	var gang := _gang(contacts)
	if (gang.get("gang", {}) as Dictionary).is_empty() or bool(gang.get("seized", false)) \
			or not net.feature_on(HISTORY if mode.begins_with("gang_log") else PACTS):
		return "gang"
	if mode == "rival" and _find("gangs", "id", _rival).is_empty():
		return "rivals"
	if mode == "rival_ask" and _find("asks", "gang", _rival).is_empty():
		return "rivals"
	if mode == "rival_harbour" and not _state.get("harbour") is Dictionary:
		return "rivals"
	return mode


func fill(contacts: Object, entry: Dictionary, mode: String) -> void:
	if _hq_mode(mode):
		_hq().fill(contacts, entry, mode)
		return
	match mode:
		"rivals":
			_fill_rivals(contacts, entry)
		"rivals_in":
			_gang_lines(contacts, entry, _with_status(_status_in))
		"rival":
			_fill_rival(contacts, entry)
		"rival_ask":
			_fill_ask(contacts, entry)
		"rival_harbour":
			_fill_harbour(contacts, entry)
		"gang_log":
			_fill_log(contacts, entry)
		"gang_log_in":
			_log_lines(contacts, entry, _in_group(_group))


# ------------------------------------------------------------------ Rivals

func _open_rivals() -> void:
	_contacts().call(&"_go", "rivals")
	ask_state()


func _fill_rivals(contacts: Object, entry: Dictionary) -> void:
	if not bool(_state.get("ok", false)):
		_note(contacts, entry, String(_state.get("reason", hood.t("Asking the server..."))))
		return
	var deal := bool(_state.get("deal", false))
	_blocked_line(contacts, entry)
	var asks := _rows("asks")
	if not asks.is_empty():
		_head(entry, hood.t("Want to be in touch"))
		for row: Dictionary in asks:
			contacts.call(&"_line", entry, String(row.get("name", "")), _left(int(row.get("left", 0))), WARN,
				_open.bind("rival_ask", String(row.get("gang", ""))))
		_head(entry, hood.t("Your list"))
	if _state.get("harbour") is Dictionary:
		var status := _harbour_status()
		contacts.call(&"_line", entry, hood.t("Harbour Boys"), _status_word(status), _status_colour(status),
			_open.bind("rival_harbour", ""))
	var gangs := _rows("gangs")
	if gangs.is_empty():
		_note(contacts, entry, hood.t("No gangs yet. Two bosses have to agree to be in touch."))
	elif _drills():
		for status: String in STATUSES:
			var some := _with_status(status)
			if not some.is_empty():
				contacts.call(&"_line", entry, _status_word(status), str(some.size()), _status_colour(status),
					_open_status.bind(status))
	else:
		_gang_lines(contacts, entry, gangs)
	if deal:
		contacts.call(&"_act", entry, hood.t("Introduce your gang"), _pick_number)
	var sent := _rows("sent")
	if not sent.is_empty():
		_head(entry, hood.t("Introductions sent"))
		for row: Dictionary in sent:
			contacts.call(&"_line", entry, String(row.get("number", "")), _left(int(row.get("left", 0))), GREY)


func _gang_lines(contacts: Object, entry: Dictionary, rows: Array) -> void:
	if rows.is_empty():
		_note(contacts, entry, hood.t("No gangs here."))
	for row: Dictionary in rows:
		var status := String(row.get("status", ""))
		var offer: Dictionary = row.get("offer", {})
		var more := ""
		if not offer.is_empty():
			more = hood.t("Your offer waits") if bool(offer.get("mine", false)) else hood.t("Made an offer")
		elif int(row.get("marked_left", 0)) > 0:
			more = hood.t("Marked traitorous")
		contacts.call(&"_line", entry, String(row.get("name", "")), _status_word(status), _status_colour(status),
			_open.bind("rival", String(row.get("id", ""))), more)


func _fill_rival(contacts: Object, entry: Dictionary) -> void:
	var row := _find("gangs", "id", _rival)
	var status := String(row.get("status", ""))
	var offer: Dictionary = row.get("offer", {})
	var marked := int(row.get("marked_left", 0))
	var pact: bool = status == "allied" or status == "truce"
	contacts.call(&"_line", entry, hood.t("Between you"), _status_word(status), _status_colour(status))
	if pact:
		contacts.call(&"_line", entry, hood.t("Runs out in"), _left(int(row.get("left", 0))))
	if marked > 0:
		contacts.call(&"_line", entry, hood.t("Marked traitorous"), _left(marked), BAD)
	var kind := String(offer.get("kind", ""))
	if not offer.is_empty():
		contacts.call(&"_line", entry, hood.t("You offered") if bool(offer.get("mine", false)) else hood.t("They offer"),
			_offer_word(kind), WARN, Callable(), String(hood.t("Open for %s")) % _left(int(offer.get("left", 0))))
	if not bool(_state.get("deal", false)):
		_note(contacts, entry, hood.t("Only the boss makes deals."))
		return
	var blocked := int(_state.get("blocked_left", 0)) > 0
	if not offer.is_empty():
		if bool(offer.get("mine", false)):
			contacts.call(&"_act", entry, hood.t("Take the offer back"), _ask.bind({"op": "withdraw", "gang": _rival}))
		else:
			if kind == "peace" or not blocked:
				_asks_first(contacts, entry, hood.t("Accept"), _accept_text(kind),
					{"op": "accept", "gang": _rival, "kind": kind})
			contacts.call(&"_act", entry, hood.t("Say no"), _ask.bind({"op": "refuse", "gang": _rival, "kind": kind}))
	elif status == "neutral":
		if not blocked:
			for offered: String in ["allied", "truce"]:
				_asks_first(contacts, entry, String(hood.t("Offer: %s")) % _offer_word(offered),
					hood.t("They have to accept it."),
					{"op": "propose", "gang": _rival, "kind": offered})
	elif status == "war":
		_asks_first(contacts, entry, hood.t("Offer peace"), hood.t("They have to accept it."),
			{"op": "propose", "gang": _rival, "kind": "peace"})
	_blocked_line(contacts, entry)
	if status == "neutral":
		_asks_first(contacts, entry, hood.t("Declare war"),
			hood.t("War starts at once and peace needs both of you."),
			{"op": "war", "gang": _rival, "sure": true}, BAD)
	if not pact:
		return
	if marked > 0:
		_asks_first(contacts, entry, hood.t("Cancel the pact for free"),
			hood.t("They are marked traitorous, so this isn't breaking it."),
			{"op": "cancel", "gang": _rival, "sure": true}, BAD)
	elif bool(_state.get("break", false)):
		_asks_first(contacts, entry, hood.t("Break the pact"),
			hood.t("Your gang is marked traitorous for 7 days: no KASTEL Network, and no new pact at first."),
			{"op": "break", "gang": _rival, "sure": true}, BAD)
	else:
		_note(contacts, entry, hood.t("Only the real boss can break it."))


func _fill_ask(contacts: Object, entry: Dictionary) -> void:
	contacts.call(&"_line", entry, hood.t("Open for"), _left(int(_find("asks", "gang", _rival).get("left", 0))))
	_note(contacts, entry, hood.t("Yes puts each gang's name on the other's list, and shows them that your number leads "
		+ "yours. No tells them nothing."))
	_asks_first(contacts, entry, hood.t("Be in touch"), hood.t("Each gang gets the other's name."),
		{"op": "meet_yes", "gang": _rival})
	contacts.call(&"_act", entry, hood.t("Say no"), _ask.bind({"op": "meet_no", "gang": _rival}))


func _harbour_status() -> String:
	return "war" if bool((_state.get("harbour", {}) as Dictionary).get("war", false)) else "neutral"


func _fill_harbour(contacts: Object, entry: Dictionary) -> void:
	var status := _harbour_status()
	contacts.call(&"_line", entry, hood.t("Between you"), _status_word(status), _status_colour(status))
	if status == "war":
		_note(contacts, entry, hood.t("They attack your gang on sight."))
	elif bool((_state["harbour"] as Dictionary).get("may", false)):
		_asks_first(contacts, entry, hood.t("Declare war"),
			hood.t("They attack every member on sight. It can never be taken back."), {"op": "harbour_war", "sure": true}, BAD)
	else:
		_note(contacts, entry, hood.t("Only the real boss can declare war."))


## To Your Friends: an introduction goes from a number's own file.
func _pick_number() -> void:
	var contacts := _contacts()
	contacts.call(&"_open_friends")
	contacts.set(&"_status", hood.t("Open the boss's number, then tap Introduce your gang."))
	contacts.call(&"_refresh", true)


func _open(mode: String, gang_id: String) -> void:
	_rival = gang_id
	if String(_contacts().get(&"_mode")) == "rivals":
		_status_in = ""
	_contacts().call(&"_go", mode)


func _open_status(status: String) -> void:
	_status_in = status
	_contacts().call(&"_go", "rivals_in")


func _blocked_line(contacts: Object, entry: Dictionary) -> void:
	var left := int(_state.get("blocked_left", 0))
	if left > 0:
		contacts.call(&"_line", entry, hood.t("No new pact for"), _left(left), BAD)


# ------------------------------------------------------------------ History

func _open_log() -> void:
	_contacts().call(&"_go", "gang_log")
	net.request("gang_log", {})


func _fill_log(contacts: Object, entry: Dictionary) -> void:
	if not bool(_log.get("ok", false)):
		_note(contacts, entry, String(_log.get("reason", hood.t("Asking the server..."))))
		return
	var rows := _log_rows()
	if rows.is_empty():
		_note(contacts, entry, hood.t("Nothing happened yet."))
	elif rows.size() <= LIST_MAX:
		_log_lines(contacts, entry, rows)
	else:
		var groups: Array = GROUPS.keys()
		for row: Dictionary in rows:
			if not groups.has(String(row.get("group", ""))):
				groups.append(String(row.get("group", "")))
		for group: String in groups:
			var some := _in_group(group)
			if not some.is_empty():
				contacts.call(&"_line", entry, _group_title(group), str(some.size()), WHITE, _open_group.bind(group))


func _open_group(group: String) -> void:
	_group = group
	_contacts().call(&"_go", "gang_log_in")


func _log_lines(contacts: Object, entry: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		contacts.call(&"_line", entry, String(row.get("text", "")), _ago(int(row.get("ago", 0))), GREY)


# ------------------------------------------------------------------ helpers

func _contacts() -> Object:
	var found: Variant = Engine.get_meta(CONTACTS) if Engine.has_meta(CONTACTS) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _gang(contacts: Object) -> Dictionary:
	var gang: Variant = contacts.get(&"_gang")
	return gang if gang is Dictionary else {}


func _note(contacts: Object, entry: Dictionary, text: String) -> void:
	contacts.call(&"_note", entry, text)


func _head(entry: Dictionary, text: String) -> void:
	(entry["list"] as VBoxContainer).add_child(_Row.head(text))


## A button that says what it does on the question screen first (contacts.gd ask_sure); YES sends `request`.
func _asks_first(contacts: Object, entry: Dictionary, text: String, warning: String, request: Dictionary,
		colour := WHITE) -> void:
	var press := func() -> void:
		contacts.call(&"ask_sure", text, [String(contacts.call(&"_screen_title")), warning], _ask.bind(request))
	contacts.call(&"_act", entry, text, press, colour)


func _rows(key: String) -> Array:
	var rows: Variant = _state.get(key, [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _log_rows() -> Array:
	var rows: Variant = _log.get("rows", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _in_group(group: String) -> Array:
	return _log_rows().filter(func(r: Dictionary) -> bool: return String(r.get("group", "")) == group)


func _with_status(status: String) -> Array:
	return _rows("gangs").filter(func(r: Dictionary) -> bool: return String(r.get("status", "")) == status)


func _find(list: String, key: String, value: String) -> Dictionary:
	for row: Dictionary in _rows(list):
		if String(row.get(key, "")) == value:
			return row
	return {}


func _drills() -> bool:
	return _rows("gangs").size() > LIST_MAX


## What waits for an answer from us, for whoever can give it.
func _waiting() -> int:
	if not bool(_state.get("deal", false)):
		return 0
	var n := _rows("asks").size()
	for row: Dictionary in _rows("gangs"):
		var offer: Dictionary = row.get("offer", {})
		if not offer.is_empty() and not bool(offer.get("mine", false)):
			n += 1
	return n


func _status_word(status: String) -> String:
	match status:
		"allied":
			return hood.t("Allied")
		"truce":
			return hood.t("Non-aggression")
		"war":
			return hood.t("At war")
	return hood.t("Neutral")


func _status_colour(status: String) -> Color:
	match status:
		"allied":
			return GOOD
		"truce":
			return WARN
		"war":
			return BAD
	return GREY


func _offer_word(kind: String) -> String:
	match kind:
		"allied":
			return hood.t("Alliance")
		"truce":
			return hood.t("Non-aggression")
	return hood.t("Peace")


func _accept_text(kind: String) -> String:
	if kind == "peace":
		return hood.t("The war ends.")
	return hood.t("It runs for days, and ending it early is breaking it.")


func _group_title(group: String) -> String:
	return hood.t(String(GROUPS.get(group, group.capitalize())))


func _left(seconds: int) -> String:
	if seconds < 3600:
		return hood.t("%d min") % maxi(ceili(seconds / 60.0), 1)
	var hours := ceili(seconds / 3600.0)
	return hood.t("%d h") % hours if hours < 24 else hood.t("%d d %d h") % [hours / 24, hours % 24]


func _ago(seconds: int) -> String:
	if seconds < 3600:
		return hood.t("%d min ago") % (seconds / 60)
	return hood.t("%d h ago") % (seconds / 3600) if seconds < 86400 else hood.t("%d d ago") % (seconds / 86400)
