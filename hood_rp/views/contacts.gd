extends Node
## Contacts app on the in-game phone. On HOOD RP servers it takes the place of the vanilla Messages app
## (views/phone_layout.gd) and is drawn the same way: the app name dim, one white line, then rows (views/phone_row.gd).
## Calling lives here (2026-12-10; Texts keeps only text threads). The home screen, in this order (SECTIONS):
##   1. Recent: every call and text of THIS phone, newest first, no grouping (`contacts_recent`). Names as saved on
##      this phone, else the number. Kept per phone on the server (the phone's line), so a stolen or handed over phone
##      shows its own history. Tap: a number's file (Call, Texts, Save), a gang member (calls them), a Kastel line.
##   2. Your Friends: the numbers saved on this phone (the texts module's contacts, `text_contacts`), also per phone:
##      whoever holds it sees who was on it and the texts with them. Add a number, rename, forget, call, text.
##   3. Your Gang: the gang screen (feature `gangs`): members ONLY by gang nickname (phones get stolen), ranks,
##      invites, nicknames. A member's file has Call: `call_dial {gang: key}`, the server finds their phone and the
##      number never reaches this client (views/calls.gd dial_gang). Under it COMING SOON: Territory and the biggest
##      gang (GANG_SOON, read only).
##   4. KASTEL Network: the network's thread (`kastel_thread`), only the messages it really sent, with the open
##      step's reply options (`kastel_reply {option}`); the starter intro quest runs on it (server
##      modules/phone_contacts.gd).
##   5. KASTEL Detection Firmware: call it (views/calls.gd dial_firmware) and it answers in character with how many
##      people are in the city; the last answer stays on its screen.
##   Then: Dial a number (the dial pad), Messages (Texts) and Police.
##   The Players row (how many were online) is gone since v0.2.105: how busy the city is comes from calling the
##   KASTEL Detection Firmware. The players screen (`contacts_players`, as the server lets you see them) is still
##   there for a gang's "Invite from Players".
## The phone's back button steps back through the screens (loader api/phone.gd `on_back`).
##
## For other views: `Engine.get_meta(&"hood_rp_contacts")` is this node.
##   is_kastel_contact(id) -> bool     a Kastel section or line: "kastel", "firmware", "KASTEL", "KDF" (the Lucky 14:
##                                     downstairs only Kastel contacts work)
##   set_kastel_only(on)               show only the Kastel sections (and refuse the others) until turned off
##   home_rows() -> Array[String]      the home screen's row titles, in order (the tester)
##
## Gang: ranks are the leader's title (Boss) and up to five ranks below it (top to bottom), each with the nicknames
## holding it; the leader renames, moves and deletes them and sets each one's rights (invite, remove lower ranks,
## promote and demote lower ranks); members with those rights get the buttons. The leader also hands over the lead
## and disbands. Gang chat if the texts app offers one.
##
## Typing (a gang name, rank name, gang nickname, a number to dial, a friend's number and name): the box only shows
## the text. Keys come from parts/phone_keys.gd (the real keyboard), so typing never depends on focus: the phone
## screen is a SubViewport that gets mouse events only. Typing starts when the screen opens and when the box is
## tapped; Enter moves on or saves, Esc stops typing.
##
## Texts: `Engine.get_meta(&"hood_rp_texts")` (views/texts.gd, the `messages` feature) with `open_thread(phone, who)`,
## `open_inbox(phone)`, `open_my_phone(phone)` (the THIS PHONE row: your number and snapping the phone, 2026-12-11,
## so it is one tap from Contacts and not hidden inside Messages) and, if it has gang threads, `open_gang(phone,
## gang_id)`. Calls:
## `Engine.get_meta(&"hood_rp_calls")` (views/calls.gd), hidden while calls are off.
##
## Requests: `gang` {op, ...}, `contacts_players` {}, `contacts_recent` {}, `text_contacts` {}, `text_contact`
## {with, name}, `kastel_thread` {}, `kastel_reply` {option}; call_dial through views/calls.gd.
## Replies: `gang_state`, `gang_result` {ok, reason}, `contacts_players` {players: [{peer, name, known, gang}]},
## `contacts_recent` {ok, line, rows, reason}, `text_contacts` {line, contacts}, `text_result`, `kastel_thread`
## {ok, msgs, options, owner, done, reason}, `text_new`. The server decides everything.
##
## Game pieces read on the client: GameState.cash_count (gang price screen), GameState.clock, Sfx (dial keys).

const APP_ID := "hood_rp_contacts"
const TEXTS_APP := "hood_rp_texts"
const MOD := "hood_rp"
const FEATURE := "gangs"
const TEXTS_FEATURE := "messages"
const PHONES_FEATURE := "phones"
const TEXTS_META := &"hood_rp_texts"
const NAME_MAX := 24
const RANK_NAME_MAX := 16
const NICK_MAX := 20
const LEADER_RANK := "leader"   # the leader's "rank" id (its title is renamed like a rank)
const REDRAW_EVERY := 1.0
const META := &"hood_rp_contacts"
const CALLS_META := &"hood_rp_calls"
## The home screen's sections, in this order (docs/contacts.md).
const SECTIONS := ["recent", "friends", "gang", "kastel", "firmware"]
const KASTEL_SECTIONS := ["kastel", "firmware"]
const KASTEL_LINE := "KASTEL"            # server modules/texts.gd KASTEL_LINE
const FIRMWARE_LINE := "KDF"             # server modules/calls.gd FIRMWARE_LINE
const KASTEL_FEATURE := "kastel_network"
const TO_MAX := 41                       # a number, or "First Last" (views/texts.gd TO_MAX)
const CONTACT_NAME_MAX := 24             # server modules/texts.gd CONTACT_NAME_MAX
const DIAL_KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "-", "0", "<"]
const MISSED_CODES := ["missed", "no_answer", "no_phone", "declined", "busy", "declined_self"]
const BUBBLE_MINE := Color(0.92, 0.92, 0.86)
const BUBBLE_THEIRS := Color(0.0, 0.0, 0.0)
## Chips, as in the Leases app.
const CHIP_RANGE := Color(0.98, 0.80, 0.16)
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.45, 0.45, 0.42)

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, list, status, title}
var _icons: Array = []               # our icon on built phones
var _messages_icons: Array = []      # vanilla Messages icons, shown again while gangs are off
## home, recent, friends, friend_add, number, kastel, firmware, dial, gang, gang_member, gang_create, gang_ranks,
## gang_rank, rank_name, nick, players, player
var _mode := "home"
var _status := ""
var _confirm := ""    # the action waiting for a second tap
var _gang := {}       # the last gang_state from the server
var _member := ""     # gang_member: the member's key
var _peer := 0        # player: their peer id
var _draft := ""      # gang_create, rank_name: the name typed so far
var _rank := ""       # gang_rank: the rank's id
var _naming := ""     # rank_name: the rank being renamed, "" for a new rank
var _nick_for := ""   # nick: "create" (a new gang), "accept" (an invite), "own", or a member's key (leader)
var _gang_draft := "" # nick for "create": the gang name typed on the screen before
var _nick_gang := ""  # nick for "accept": the gang id invited to
var _redraw_left := 0.0
var _people: Array = []  # the last contacts_players list: [{peer, name, known, gang}]
var _recent: Array = []        # contacts_recent rows: [{kind, dir, with, gang, name, saved, code, at, gt}]
var _recent_asked := false
var _recent_reason := ""
var _friends: Array = []       # text_contacts: [{number, name, out}] (this phone's saved numbers)
var _kastel := {}              # the last kastel_thread
var _firmware := {}            # the firmware's last answer: {text, count}
var _file := {}                # number: {with, name, saved}
var _file_from := "recent"     # the screen a number's file was opened from
var _friend_step := "number"   # friend_add: "number", then "name"
var _friend_number := ""       # friend_add: the number typed (or the file's)
var _kastel_only := false      # the Lucky 14 (another view): only the Kastel sections
var _hooked_calls := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	# Registered at load, like every phone app: the phone builds its grid once. While `gangs` is off the icon is
	# hidden and vanilla Messages is shown again (_apply_icons).
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Contacts",
		"glyph": &"contact",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Contacts app", MOD)
		return
	hood.phone.on_built(_on_phone_built)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(_on_shared_changed)
	net.on("gang_state", _on_gang_state)
	net.on("gang_result", _on_gang_result)
	net.on("contacts_players", _on_players)
	net.on("contacts_recent", _on_recent)
	net.on("text_contacts", _on_friends)
	net.on("text_result", _on_text_result)
	net.on("kastel_thread", _on_kastel)
	net.on("text_new", _on_text_new)
	_hook_layout.call_deferred()   # after every view's setup: phone_layout.gd may load after this one


# ------------------------------------------------------------------ police phone

## A police phone (phone_layout.gd police_phone, asked 2026-12-11): no KASTEL Network row or thread, no Your Gang
## section and no Kastel rows in Recent, on duty and off. The firmware (a line counter) stays.
const POLICE_HIDDEN_ROWS := ["kastel", "gang"]
const POLICE_HIDDEN_MODES := ["kastel", "gang", "gang_member", "gang_create", "gang_ranks", "gang_rank", "rank_name",
	"nick"]


func _hook_layout() -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and layout.has_signal(&"police_phone_changed") 			and not layout.is_connected(&"police_phone_changed", _on_police_phone):
		layout.connect(&"police_phone_changed", _on_police_phone)


func _on_police_phone(_now: bool) -> void:
	_refresh(true)


## True while this is a police phone: the illegal rows are gone.
func police_phone() -> bool:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout != null and layout.has_method(&"police_phone") and bool(layout.call(&"police_phone"))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for other views

## Is this a Kastel contact (a section id or a line)? The Lucky 14 keeps only these working downstairs.
static func is_kastel_contact(id: String) -> bool:
	var s := id.strip_edges()
	return s in KASTEL_SECTIONS or s.to_upper() in [KASTEL_LINE, FIRMWARE_LINE]


## Only the Kastel sections (the Lucky 14 downstairs), or everything again.
func set_kastel_only(on: bool) -> void:
	if _kastel_only == on:
		return
	_kastel_only = on
	if on and not _mode in ["home", "kastel", "firmware"]:
		_go("home")
	else:
		_refresh(true)


## The home screen's row titles in order, as drawn (the five SECTIONS first).
func home_rows() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in _home_entries():
		out.append(String(row["title"]))
	return out


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var title: Control = ui.title("CONTACTS")
	page.add_child(title)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "title": title.get_child(0)}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_go("home")
	_ask_server()
	_ask_lists()


func _on_back(_page: Control, _phone) -> bool:
	match _mode:
		"gang", "players", "recent", "friends", "kastel", "firmware", "dial":
			_go("home")
		"number":
			_go(_file_from)
			_ask_lists()
		"friend_add":
			if not _file.is_empty():
				_go("number")
			else:
				_go("friends")
				_ask_lists()
		"gang_member", "gang_create", "gang_ranks":
			_go("gang")
		"gang_rank":
			_go("gang_ranks")
		"rank_name":
			_go("gang_rank" if _naming != "" else "gang_ranks")
		"nick":
			if _nick_for == "create":
				_draft = _gang_draft
				_go("gang_create")
				_start_name_typing()
			elif _nick_for != "own" and _nick_for != "accept":
				_go("gang_member")
			else:
				_go("gang")
		"player":
			_go("players")
		_:
			return false
	return true


func _on_phone_built(phone, _root: Control) -> void:
	if not phone.get(&"_apps_box") is Node:
		return
	var icon: Node = _icon_of(phone, APP_ID)
	if icon is CanvasItem:
		_icons.append(icon)
	var messages: Node = _icon_of(phone, "messages")
	if messages is CanvasItem:
		_messages_icons.append(messages)
	_apply_icons.call_deferred()


## The live icon on this phone's grid that opens app `id`: by id through phone_layout.gd `icon_of` (right after a
## rebuild the icons can still carry generated names), else by its "App_<id>" name.
func _icon_of(phone, id: String) -> Node:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and is_instance_valid(layout) and layout.has_method(&"icon_of"):
		return layout.call(&"icon_of", phone, id)
	var grid: Variant = phone.get(&"_apps_box") if phone != null else null
	return (grid as Node).get_node_or_null(NodePath("App_" + id)) if grid is Node else null


## Our icon shows while RP and `gangs` are on. phone_layout.gd hides vanilla Messages whenever Contacts is
## registered; while `gangs` is off on an RP server, show Messages again (deferred: after phone_layout's _apply).
func _apply_icons() -> void:
	return   # phone_layout.gd owns every icon now (nine-icon phone, NESTED apps); kept for the call sites
	_icons = _icons.filter(func(i) -> bool: return is_instance_valid(i))
	_messages_icons = _messages_icons.filter(func(i) -> bool: return is_instance_valid(i))
	var on: bool = net.feature_on(FEATURE)
	for icon: CanvasItem in _icons:
		icon.visible = on
	if net.active and not on:
		var restricted: bool = Engine.has_meta(&"hood_rp_phone") and \
			not (Engine.get_meta(&"hood_rp_phone").get(&"_allowed") as Array).is_empty()
		if not restricted:
			for icon: CanvasItem in _messages_icons:
				icon.visible = true


func _on_active_changed(_on: bool) -> void:
	_gang = {}
	_people = []
	_recent = []
	_recent_asked = false
	_friends = []
	_kastel = {}
	_firmware = {}
	_file = {}
	_kastel_only = false
	_apply_icons.call_deferred()
	_go("home")
	if net.active:
		_ask_server()


func _on_shared_changed(key: String, _value: Variant) -> void:
	if key == "features":
		_apply_icons.call_deferred()
		if net.feature_on(FEATURE) and _gang.is_empty():
			_ask_server()
	if key in ["features", "gangs"] and not _typing_screen():
		_refresh()


func _on_gang_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var had_invite := not (_gang.get("invite", {}) as Dictionary).is_empty()
	_gang = data
	if _mode == "gang_member" and _member_row(_member).is_empty():
		_mode = "gang"
	if _mode == "gang_create" and not (_gang.get("gang", {}) as Dictionary).is_empty():
		_mode = "gang"
	if _mode in ["gang_ranks", "gang_rank", "rank_name"] and (_gang.get("gang", {}) as Dictionary).is_empty():
		_mode = "gang"
	if _mode == "gang_rank" and not _rank_exists(_rank):
		_mode = "gang_ranks"
	if _mode == "rank_name" and not bool((_gang.get("can", {}) as Dictionary).get("ranks", false)):
		_mode = "gang"
	if _mode == "nick":
		var in_gang := not (_gang.get("gang", {}) as Dictionary).is_empty()
		var joining := _nick_for == "create" or _nick_for == "accept"
		if joining and in_gang:
			_mode = "gang"   # started or joined
		elif _nick_for == "accept" and (_gang.get("invite", {}) as Dictionary).is_empty():
			_mode = "gang"   # the invite is gone
		elif not joining and not in_gang:
			_mode = "gang"
		elif not joining and _nick_for != "own" and _member_row(_nick_for).is_empty():
			_mode = "gang"
	if not had_invite and not (_gang.get("invite", {}) as Dictionary).is_empty() and _mode == "home":
		_status = hood.t("You have a gang invite.")
	if not _typing_screen():
		_refresh()


func _on_gang_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool(data.get("ok", false))
	_status = String(data.get("reason", ""))
	hood.ui.toast(_status, 1 if ok else 2)
	if ok and _mode == "gang_create":
		_draft = ""
		_mode = "gang"
	elif ok and _mode == "rank_name":
		_draft = ""
		_mode = "gang_rank" if _naming != "" and _rank_exists(_naming) else "gang_ranks"
		_rank = _naming
	elif ok and _mode == "nick":
		_draft = ""
		_gang_draft = ""
		if _nick_for == "create" or _nick_for == "accept" or _nick_for == "own" or _member_row(_nick_for).is_empty():
			_mode = "gang"
		else:
			_member = _nick_for
			_mode = "gang_member"
	_confirm = ""
	_refresh(true)


func _on_players(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("players") is Array:
		return
	_people = (data as Dictionary)["players"]
	if _mode in ["home", "players", "player"]:
		_refresh()


## Gang state and the players list, both at once (the server answers each).
func _ask_server() -> void:
	net.request("gang", {"op": "state"})
	net.request("contacts_players", {})


# ------------------------------------------------------------------ drawing

func _go(mode: String) -> void:
	_mode = mode
	_status = ""
	_confirm = ""
	_refresh(true)


## force: also redraw the name screen (which holds a text field).
func _refresh(force := false) -> void:
	if _typing_screen() and not force:
		return
	if not _typing_screen():
		_stop_name_typing()
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _fill(entry: Dictionary) -> void:
	if _mode in POLICE_HIDDEN_MODES and police_phone():
		_mode = "home"   # a police phone has no Kastel thread or gang screens
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "CONTACTS"
	if not net.active:
		status.text = hood.t("Contacts work on HOOD RP servers only.")
		return
	var lines := {"home": "Pick a section.", "gang": "Your crew.", "gang_member": "File.",
		"gang_create": "Name your gang.", "gang_ranks": "Ranks, top to bottom.", "gang_rank": "Rank.",
		"rank_name": "Name the rank.", "nick": "Your gang nickname.",
		"players": "Pick someone to invite. How many are in town? Call the KASTEL Detection Firmware.",
		"player": "File.", "recent": "Calls and texts on this phone.", "friends": "Numbers saved on this phone.",
		"friend_add": "Save a number on this phone.", "number": "File.", "kastel": "The network's line.",
		"firmware": "Kastel's line counter.", "dial": "Dial a number."}
	if _kastel_only and not _mode in ["home", "kastel", "firmware"]:
		_mode = "home"
	status.text = _status if _status != "" else hood.t(String(lines.get(_mode, "")))
	match _mode:
		"recent":
			(entry["title"] as Label).text = "RECENT"
			_fill_recent(entry)
		"friends":
			(entry["title"] as Label).text = "YOUR FRIENDS"
			_fill_friends(entry)
		"friend_add":
			(entry["title"] as Label).text = "YOUR FRIENDS"
			_fill_friend_add(entry)
		"number":
			(entry["title"] as Label).text = "CONTACT"
			_fill_number(entry)
		"kastel":
			(entry["title"] as Label).text = "KASTEL NETWORK"
			_fill_kastel(entry)
		"firmware":
			(entry["title"] as Label).text = "KASTEL FIRMWARE"
			_fill_firmware(entry)
		"dial":
			(entry["title"] as Label).text = "CALL"
			_fill_dial(entry)
		"gang", "gang_member", "gang_create", "gang_ranks", "gang_rank", "rank_name", "nick":
			(entry["title"] as Label).text = "YOUR GANG"
			if not net.feature_on(FEATURE):
				status.text = hood.t("Gangs are switched off on this server.")
				return
			match _mode:
				"nick":
					_fill_nick(entry)
				"gang_member":
					_fill_member(entry)
				"gang_create":
					_fill_create(entry)
				"gang_ranks":
					_fill_ranks(entry)
				"gang_rank":
					_fill_rank(entry)
				"rank_name":
					_fill_rank_name(entry)
				_:
					_fill_gang(entry)
		"players":
			(entry["title"] as Label).text = "PLAYERS"
			_fill_players(entry)
		"player":
			(entry["title"] as Label).text = "PLAYERS"
			_fill_player(entry)
		_:
			_fill_home(entry)


## The home screen's sections (presentation pass 2026-12-11): row id -> [title, a line of context], put before the
## first row of each group. Headings only: the rows and their order are _home_entries'.
const HOME_HEADINGS := {
	"recent": ["PEOPLE", "Your calls, texts and the numbers you saved."],
	"gang": ["YOUR GANG", "Your crew, its ranks and its chat."],
	"kastel": ["KASTEL", "The network that runs every phone line in the city."],
	"firmware": ["KASTEL", "The network that runs every phone line in the city."],
	"dial": ["CALL AND TEXT", "Reach anyone in the city by number or by name."],
	"players": ["CALL AND TEXT", "Reach anyone in the city by number or by name."],
	"police": ["POLICE", "Tickets, arrests and the force."],
	"myphone": ["THIS PHONE", "Snap it to break and wipe it, with a confirm tap first."],
}


func _fill_home(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var headed := {}
	for row: Dictionary in _home_entries():
		var heading: Variant = HOME_HEADINGS.get(String(row.get("id", "")))
		if heading is Array and not headed.has((heading as Array)[0]):
			headed[(heading as Array)[0]] = true
			list.add_child(_Row.section(ui, hood.t(String(heading[0])), hood.t(String(heading[1]))))
		list.add_child(_Row.make(ui, row["glyph"], String(row["title"]), String(row["sub"]), String(row["chip"]),
			row["colour"], row["press"]))
	if _kastel_only:
		list.add_child(_dim(ui, hood.t("No service: only the Kastel network reaches you down here.")))


## The home rows in order: the five SECTIONS, then the extras. [{id, glyph, title, sub, chip, colour, press}].
func _home_entries() -> Array:
	var rows: Array = []
	# 1. Recent
	var n := _recent.size()
	rows.append({"id": "recent", "glyph": &"news", "title": hood.t("Recent"),
		"sub": hood.t("Calls and texts on this phone") if n == 0 else hood.t("%d calls and texts") % n,
		"chip": hood.t("OPEN"), "colour": CHIP_WHITE, "press": _open_recent})
	# 2. Your Friends
	rows.append({"id": "friends", "glyph": &"friends", "title": hood.t("Your Friends"),
		"sub": hood.t("Numbers saved on this phone"), "chip": "%d" % _friends.size(), "colour": CHIP_WHITE,
		"press": _open_friends})
	# 3. Your Gang
	var gang: Dictionary = _gang.get("gang", {})
	var invite: Dictionary = _gang.get("invite", {})
	var sub: String = hood.t("Not in a gang")
	var chip: String = hood.t("NONE")
	var colour := CHIP_GREY
	if not net.feature_on(FEATURE):
		sub = hood.t("Gangs are off on this server")
		chip = hood.t("OFF")
	elif bool(_gang.get("police", false)):
		sub = hood.t("Police officers can't join gangs")
		chip = hood.t("POLICE")
	elif not gang.is_empty():
		sub = hood.t("%s, %d online") % [String(gang.get("name", "")), _online_members()]
		chip = String(_gang.get("rank_name", "")).to_upper()
		colour = CHIP_GOOD
	elif not invite.is_empty():
		sub = hood.t("%s invites you to %s") % [String(invite.get("from", "")), String(invite.get("name", ""))]
		chip = hood.t("INVITE")
		colour = CHIP_RANGE
	rows.append({"id": "gang", "glyph": &"crew", "title": hood.t("Your Gang"), "sub": sub, "chip": chip,
		"colour": colour, "press": _go.bind("gang")})
	# 4. KASTEL Network
	var waiting := int(_kastel.get("unread", 0))
	rows.append({"id": "kastel", "glyph": &"messages", "title": hood.t("KASTEL Network"),
		"sub": hood.t("The network's messages") if net.feature_on(KASTEL_FEATURE) else hood.t("Quiet on this server"),
		"chip": hood.t("%d NEW") % waiting if waiting > 0 else hood.t("OPEN"),
		"colour": CHIP_GOOD if waiting > 0 else CHIP_WHITE, "press": _open_kastel})
	# 5. KASTEL Detection Firmware
	rows.append({"id": "firmware", "glyph": &"lock", "title": hood.t("KASTEL Detection Firmware"),
		"sub": hood.t("Call it: how busy is the city?"), "chip": hood.t("CALL"), "colour": CHIP_RANGE,
		"press": _go.bind("firmware")})
	if police_phone():
		rows = rows.filter(func(r: Dictionary) -> bool: return not POLICE_HIDDEN_ROWS.has(String(r["id"])))
	var this_phone := _this_phone_row()
	if _kastel_only:
		var kept := rows.filter(func(r: Dictionary) -> bool: return KASTEL_SECTIONS.has(String(r["id"])))
		if not this_phone.is_empty():
			kept.append(this_phone)   # snapping is your own hands, not the network: it works downstairs too
		return kept
	# the rest
	if _calls() != null:
		rows.append({"id": "dial", "glyph": &"plus", "title": hood.t("Dial a number"),
			"sub": hood.t("Type or tap a number"), "chip": hood.t("DIAL"), "colour": CHIP_WHITE, "press": _open_dial})
	var texts = _texts()
	if texts != null and texts.has_method(&"open_inbox") and net.feature_on(TEXTS_FEATURE):
		rows.append({"id": "messages", "glyph": &"messages", "title": hood.t("Messages"),
			"sub": hood.t("Your text messages"), "chip": hood.t("OPEN"), "colour": CHIP_WHITE,
			"press": _open_messages})
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and layout.app_ready("hood_rp_police"):
		rows.append({"id": "police", "glyph": &"vest", "title": hood.t("Police"),
			"sub": hood.t("Tickets, arrests, the force"), "chip": hood.t("OPEN"), "colour": CHIP_WHITE,
			"press": func() -> void: layout.open_from(_phone_of_pages(), APP_ID, "hood_rp_police")})
	if not this_phone.is_empty():
		rows.push_front(this_phone)   # at the top, where a player looks for it (G9)
	return rows


## The THIS PHONE row: My phone in views/texts.gd (your number, Snap with a confirm tap). {} while phones or texts
## are off, or the texts view has no open_my_phone.
func _this_phone_row() -> Dictionary:
	var texts = _texts()
	if texts == null or not texts.has_method(&"open_my_phone") or not net.feature_on(PHONES_FEATURE):
		return {}
	return {"id": "myphone", "glyph": &"contact", "title": hood.t("SNAP PHONE"),
		"sub": hood.t("Break and wipe this phone. Your number stays shown"), "chip": hood.t("SNAP"), "colour": CHIP_BAD,
		"press": _open_my_phone}


func _open_my_phone() -> void:
	var texts = _texts()
	if texts != null and texts.has_method(&"open_my_phone"):
		_came_from(true)
		texts.open_my_phone(_phone_of_pages())


func _open_messages() -> void:
	var texts = _texts()
	if texts != null and texts.has_method(&"open_inbox"):
		_came_from(false)
		texts.open_inbox(_phone_of_pages())


## The phone window of a built page (the game has one), or null.
func _phone_of_pages():
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]):
			return entry["ui"].phone
	return null


# ------------------------------------------------------------------ Recent

func _ask_recent() -> void:
	_recent_asked = true
	net.request("contacts_recent", {})


## Recent and Your Friends, from the server (this phone's).
func _ask_lists() -> void:
	_ask_recent()
	if net.feature_on(TEXTS_FEATURE):
		net.request("text_contacts", {})


func _open_recent() -> void:
	_go("recent")
	_ask_recent()


func _on_recent(data: Variant) -> void:
	if not data is Dictionary:
		return
	var rows: Variant = (data as Dictionary).get("rows", [])
	var police := police_phone()
	_recent = []
	if rows is Array:
		for r: Variant in rows:
			if r is Dictionary and not (police and String((r as Dictionary).get("with", "")) == KASTEL_LINE):
				_recent.append(r)
	_recent_reason = "" if bool((data as Dictionary).get("ok", false)) else String((data as Dictionary).get("reason", ""))
	if _mode in ["home", "recent"]:
		_refresh()


func _fill_recent(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if _recent_reason != "":
		list.add_child(_dim(ui, _recent_reason))
		return
	if _recent.is_empty():
		list.add_child(_dim(ui, hood.t("No calls or texts on this phone yet.") if _recent_asked \
			else hood.t("Asking the server...")))
		return
	var police := police_phone()
	for row: Dictionary in _recent:
		if police and String(row.get("with", "")) == KASTEL_LINE:
			continue   # a police phone has no Kastel line
		var is_call := String(row.get("kind", "")) == "call"
		var out := String(row.get("dir", "")) == "out"
		var missed := is_call and MISSED_CODES.has(String(row.get("code", "")))
		var what: String
		if is_call and missed:
			what = hood.t("No answer") if out else hood.t("Missed call")
		elif is_call:
			what = hood.t("Call out") if out else hood.t("Call in")
		else:
			what = hood.t("Text sent") if out else hood.t("Text received")
		var when := _clock(int(row.get("gt", 0)))
		if when == "":
			when = hood.t("CALL") if is_call else hood.t("TEXT")
		var colour := CHIP_BAD if missed else (CHIP_WHITE if out else CHIP_GOOD)
		list.add_child(_Row.make(ui, &"contact" if is_call else &"messages", String(row.get("name", "?")), what, when,
			colour, _open_recent_row.bind(row)))


## A Recent row tapped: a gang member is called back (by key), a Kastel line opens its screen, a number its file.
func _open_recent_row(row: Dictionary) -> void:
	var with := String(row.get("with", ""))
	var gang := String(row.get("gang", ""))
	if with == "" and gang != "":
		_call_gang(gang)
	elif with == KASTEL_LINE:
		_open_kastel()
	elif with == FIRMWARE_LINE:
		_go("firmware")
	elif with != "":
		_open_file(with, String(row.get("name", with)), bool(row.get("saved", false)), "recent")


# ------------------------------------------------------------------ Your Friends

func _open_friends() -> void:
	_go("friends")
	if net.feature_on(TEXTS_FEATURE):
		net.request("text_contacts", {})


func _on_friends(data: Variant) -> void:
	if not data is Dictionary:
		return
	var rows: Variant = (data as Dictionary).get("contacts", [])
	_friends = (rows as Array).filter(func(r) -> bool:
		return r is Dictionary and String((r as Dictionary).get("number", "")) != KASTEL_LINE) if rows is Array else []
	if _mode in ["home", "friends", "dial"] and not _typing_screen():
		_refresh()


func _fill_friends(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if not net.feature_on(TEXTS_FEATURE):
		list.add_child(_dim(ui, hood.t("Saving numbers needs text messages on this server.")))
		return
	list.add_child(_Row.make(ui, &"plus", hood.t("Add a number"), hood.t("Save someone on this phone"), "+",
		CHIP_RANGE, _open_friend_add.bind("")))
	if _friends.is_empty():
		list.add_child(_dim(ui, hood.t("Nobody saved on this phone yet.")))
	for row: Dictionary in _friends:
		var number := String(row.get("number", ""))
		var out := bool(row.get("out", false))
		list.add_child(_Row.make(ui, &"person", String(row.get("name", "")), number,
			hood.t("OFF") if out else hood.t("OPEN"), CHIP_BAD if out else CHIP_WHITE,
			_open_file.bind(number, String(row.get("name", "")), true, "friends")))


## Save a number: type it (unless `number` is given: a file's Save / Rename), then a name.
func _open_friend_add(number: String) -> void:
	_friend_number = number
	_friend_step = "name" if number != "" else "number"
	_draft = String(_file.get("name", "")) if number != "" and bool(_file.get("saved", false)) else ""
	if number == "":
		_file = {}
		_file_from = "friends"
	_go("friend_add")
	_start_name_typing()


func _fill_friend_add(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if _friend_step == "name":
		_file_head(phone, list, _friend_number)
	_name_box(entry)
	var rules: Label = phone._mono_label(hood.t("A number: 555-0142, 5550142 or 0142\nEnter: next, Esc: stop typing")
		if _friend_step == "number" else hood.t("A name, 1 to 24 characters\nEnter: save, Esc: stop typing"), 11,
		PhoneWindow.DIM)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(rules)
	list.add_child(ui.button(hood.t("Next: a name") if _friend_step == "number" else hood.t("Save on this phone"),
		_friend_enter))
	_show_name()


func _friend_enter() -> void:
	var text := _draft.strip_edges()
	if _friend_step == "number":
		if text == "":
			_status = hood.t("Type a number first.")
			_refresh(true)
			return
		_friend_number = text.left(TO_MAX)
		_friend_step = "name"
		_draft = ""
		_status = ""
		_refresh(true)
		_start_name_typing()
		return
	if text == "":
		_status = hood.t("Type a name first.")
		_refresh(true)
		return
	_status = hood.t("Saving...")
	if not net.request("text_contact", {"with": _friend_number, "name": text.left(CONTACT_NAME_MAX)}):
		_status = hood.t("Not connected to an RP server.")
	_refresh(true)


## text_result answers our saves (views/texts.gd toasts them; this only moves the screen on).
func _on_text_result(data: Variant) -> void:
	if not data is Dictionary or not _mode in ["friend_add", "number"]:
		return
	var d: Dictionary = data
	if not bool(d.get("ok", false)):
		_status = String(d.get("reason", ""))
		_refresh(true)
		return
	if not bool(d.get("contact", false)):
		return
	var with := String(d.get("with", ""))
	_draft = ""
	_stop_name_typing()
	if _mode == "friend_add" or String(_file.get("with", "")) == with:
		_file = {"with": with, "name": String(d.get("name", with)), "saved": bool(d.get("saved", false))}
		_go("number")
		_status = String(d.get("reason", ""))
		_refresh(true)
	_ask_lists()


# ------------------------------------------------------------------ a number's file

func _open_file(with: String, name: String, saved: bool, from: String) -> void:
	_file = {"with": with, "name": name, "saved": saved}
	_file_from = from
	_go("number")


func _fill_number(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if _file.is_empty():
		_mode = "home"
		_fill_home(entry)
		return
	var with := String(_file.get("with", ""))
	var saved := bool(_file.get("saved", false))
	_file_head(phone, list, String(_file.get("name", with)))
	list.add_child(phone._make_id_line(hood.t("Number"), with))
	list.add_child(phone._make_id_line(hood.t("On this phone"), hood.t("Saved") if saved else hood.t("Not saved")))
	if _calls() != null:
		list.add_child(ui.button(hood.t("Call"), func() -> void: _call_number(with)))
	var texts = _texts()
	if texts != null and texts.has_method(&"open_thread"):
		list.add_child(ui.button(hood.t("Texts"), func() -> void:
			_came_from(true)
			texts.open_thread(ui.phone, with)))
	if net.feature_on(TEXTS_FEATURE):
		list.add_child(ui.button(hood.t("Rename") if saved else hood.t("Save as a friend"), _open_friend_add.bind(with)))
		if saved:
			list.add_child(ui.button(_confirm_label("forget", hood.t("Forget this number")), func() -> void:
				if _confirmed("forget"):
					net.request("text_contact", {"with": with, "name": ""})))


# ------------------------------------------------------------------ KASTEL Network

func _open_kastel() -> void:
	if police_phone():
		return   # a police phone has no Kastel thread
	_go("kastel")
	_ask_kastel()


func _ask_kastel() -> void:
	net.request("kastel_thread", {})


func _on_kastel(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if d.get("msgs") is Array:
		_kastel = d
		_status = ""
	else:   # a refused reply: keep the thread on screen, say why
		_status = String(d.get("reason", ""))
		if _kastel.is_empty():
			_kastel = d
	if _mode in ["home", "kastel"]:
		_refresh()


## A new network text: ask for the thread again while its screen is up (marks it read, brings the options).
func _on_text_new(data: Variant) -> void:
	if not data is Dictionary or String((data as Dictionary).get("with", "")) != KASTEL_LINE:
		return
	if _mode == "kastel" and _page_visible():
		_ask_kastel()
		return
	_kastel["unread"] = int(_kastel.get("unread", 0)) + 1
	if _mode == "home":
		_refresh()


func _fill_kastel(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if not net.feature_on(KASTEL_FEATURE):
		list.add_child(_dim(ui, hood.t("The Kastel network is quiet on this server.")))
		return
	if _kastel.is_empty():
		list.add_child(_dim(ui, hood.t("Asking the network...")))
		return
	if not _kastel.get("msgs") is Array:
		list.add_child(_dim(ui, String(_kastel.get("reason", ""))))
		return
	var msgs: Array = _kastel["msgs"]
	if msgs.is_empty():
		list.add_child(_dim(ui, hood.t("Nothing from the network yet.")))
	for msg: Variant in msgs:
		if msg is Dictionary:
			list.add_child(_bubble(phone, msg))
	var options: Array = _kastel.get("options", []) if _kastel.get("options") is Array else []
	for o: Variant in options:
		if o is Dictionary:
			var id := String((o as Dictionary).get("id", ""))
			list.add_child(ui.button(String((o as Dictionary).get("label", "")), _kastel_reply.bind(id)))
	if options.is_empty() and not msgs.is_empty():
		var why := ""
		if not bool(_kastel.get("owner", true)):
			why = hood.t("Not your phone: the network won't talk to you.")
		elif bool(_kastel.get("done", false)):
			why = hood.t("The network has nothing more for you.")
		if why != "":
			list.add_child(_dim(ui, why))
	_scroll_to_end(entry)


func _kastel_reply(id: String) -> void:
	_status = hood.t("Sending...")
	if not net.request("kastel_reply", {"option": id}):
		_status = hood.t("Not connected to an RP server.")
	_refresh(true)


## One message, as in Texts: the phone's own on the right in the light fill, the network's on the left outlined.
func _bubble(phone, msg: Dictionary) -> Control:
	var mine := bool(msg.get("mine", false))
	var box := PanelContainer.new()
	var sb: StyleBoxFlat = phone._phone_box(BUBBLE_MINE if mine else BUBBLE_THEIRS, PhoneWindow.OUTLINE)
	sb.set_border_width_all(1 if not mine else 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	box.add_theme_stylebox_override("panel", sb)
	box.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	box.add_child(col)
	var text := String(msg.get("body", ""))
	var body: Label = phone._mono_label(text, 13, Color.BLACK if mine else PhoneWindow.FG)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.custom_minimum_size = Vector2(minf(13.0 * 0.62 * text.length() + 4.0, 220.0), 0)
	col.add_child(body)
	var when: Label = phone._mono_label(_clock(int(msg.get("gt", 0))), 10,
		Color(0.25, 0.25, 0.22) if mine else PhoneWindow.DIM)
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(when)
	return box


func _scroll_to_end(entry: Dictionary) -> void:
	await get_tree().process_frame
	var list: Variant = entry.get("list")
	if not is_instance_valid(list):
		return
	var scroll := (list as Node).get_parent().get_parent() as ScrollContainer   # list <- margin <- scroll
	if scroll != null:
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


# ------------------------------------------------------------------ KASTEL Detection Firmware

func _fill_firmware(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	_file_head(phone, list, hood.t("KASTEL Detection Firmware"))
	var about: Label = phone._mono_label(hood.t("The Kastel count every phone on their lines. Call, and they tell you how busy the city is."), 12, PhoneWindow.DIM)
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(about)
	if not _firmware.is_empty():
		var said: Label = phone._mono_label(String(_firmware.get("text", "")), 14, PhoneWindow.FG)
		said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		list.add_child(phone._padded(said, 4, 8, 4, 4))
	if _calls() != null:
		list.add_child(ui.button(hood.t("Call"), _call_firmware))
	else:
		list.add_child(_dim(ui, hood.t("Phone calls are off on this server.")))


func _call_firmware() -> void:
	var calls = _calls()
	if calls == null or not calls.has_method(&"dial_firmware"):
		return
	_hook_calls(calls)
	if calls.dial_firmware():
		_status = hood.t("Calling...")
		_refresh(true)


## Every call_state (views/calls.gd state_changed): the firmware's answer stays on its screen.
func _on_call_state(d: Dictionary) -> void:
	if String(d.get("code", "")) == "firmware":
		_firmware = {"text": String(d.get("text", "")), "count": int(d.get("count", 0))}
		_status = ""
		if _mode == "firmware":
			_refresh()
	elif _mode == "firmware" and String(d.get("state", "")) in ["refused", "ended"]:
		_status = String(d.get("text", ""))
		_refresh()


func _hook_calls(calls) -> void:
	if _hooked_calls or not calls.has_signal(&"state_changed"):
		return
	_hooked_calls = true
	calls.connect(&"state_changed", _on_call_state)


# ------------------------------------------------------------------ dial pad

func _open_dial() -> void:
	_draft = ""
	_go("dial")
	if net.feature_on(TEXTS_FEATURE):
		net.request("text_contacts", {})
	_start_name_typing()


func _fill_dial(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	_name_box(entry)
	var row: HBoxContainer = null
	for i in DIAL_KEYS.size():
		if i % 3 == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 12)
			list.add_child(row)
		var key: String = DIAL_KEYS[i]
		var btn: Button = ui.button(key, _dial_key.bind(key))
		btn.custom_minimum_size = Vector2(64, 0)
		row.add_child(btn)
	list.add_child(ui.button(hood.t("Call"), func() -> void: _call_number(_draft)))
	for c: Dictionary in _friends:
		if bool(c.get("out", false)):
			continue
		list.add_child(_Row.make(ui, &"person", String(c.get("name", "")), String(c.get("number", "")), hood.t("CALL"),
			CHIP_RANGE, _call_number.bind(String(c.get("number", "")))))
	_show_name()


## One dial key: a digit or "-" goes on the end of the number, "<" takes one off.
func _dial_key(key: String) -> void:
	if key == "<":
		_draft = _draft.left(-1)
	elif _draft.length() < TO_MAX:
		_draft += key
	if Sfx != null and Sfx.has_sound(&"ui_phone_click"):
		Sfx.play_ui(&"ui_phone_click", -14.0)
	_show_name()


# ------------------------------------------------------------------ calling (views/calls.gd)

## The calls view, or null while calls are off or it is missing.
func _calls():
	if not Engine.has_meta(CALLS_META):
		return null
	var calls = Engine.get_meta(CALLS_META)
	if not is_instance_valid(calls) or not calls.has_method(&"dial") or not bool(calls.call(&"available")):
		return null
	return calls


func _call_number(who: String) -> void:
	var calls = _calls()
	if calls == null or who.strip_edges() == "":
		return
	if _kastel_only and not is_kastel_contact(who):
		_status = hood.t("No service: only the Kastel network reaches you down here.")
		_refresh(true)
		return
	_hook_calls(calls)
	_stop_name_typing()
	calls.dial(who.strip_edges().left(TO_MAX))


## A gang member by key: the server finds their phone; their number never comes here.
func _call_gang(key: String) -> void:
	var calls = _calls()
	if calls == null or not calls.has_method(&"dial_gang"):
		return
	if _kastel_only:
		_status = hood.t("No service: only the Kastel network reaches you down here.")
		_refresh(true)
		return
	_hook_calls(calls)
	calls.dial_gang(key)


func _page_visible() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


## Game seconds -> "14:05" today, else "D3 14:05" (views/texts.gd _clock).
func _clock(game_seconds: int) -> String:
	if game_seconds <= 0:
		return ""
	var day := game_seconds / 86400 + 1
	var minutes := (game_seconds % 86400) / 60
	var hm := "%02d:%02d" % [minutes / 60, minutes % 60]
	var today := int(GameState.clock()) + 1
	return hm if day == today else "D%d %s" % [day, hm]


# ------------------------------------------------------------------ gang

func _fill_gang(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if _gang.is_empty():
		list.add_child(_dim(ui, hood.t("Asking the server...")))
		return
	if bool(_gang.get("police", false)):
		list.add_child(_dim(ui, hood.t("Police officers can't be in a gang.")))
		return
	var invite: Dictionary = _gang.get("invite", {})
	if not invite.is_empty():
		list.add_child(_Row.make(ui, &"crew", String(invite.get("name", "")),
			hood.t("%s invites you to join") % String(invite.get("from", "")), hood.t("INVITE"), CHIP_RANGE, Callable()))
		list.add_child(ui.button(hood.t("Join %s") % String(invite.get("name", "")), _open_nick.bind("accept",
			String(invite.get("gang", "")))))
		list.add_child(ui.button(hood.t("Say no"), _ask.bind({"op": "decline"})))
	var gang: Dictionary = _gang.get("gang", {})
	if gang.is_empty():
		if invite.is_empty():
			list.add_child(_dim(ui, hood.t("You're not in a gang.")))
		var price := int(_gang.get("price", 0))
		if not bool(_gang.get("seized", false)):   # someone else's phone (docs/phones.md): read only
			list.add_child(ui.button(hood.t("Start a gang ($%d)") % price, _open_create))
		_gang_soon(ui, list)
		return
	var leader := int(_gang.get("level", -1)) == 0
	var size := int(gang.get("size", 0))
	var cap := int(gang.get("max", 0))
	_file_head(phone, list, String(gang.get("name", "")))
	list.add_child(phone._make_id_line(hood.t("Members"), "%d of %d" % [size, cap] if cap > 0 else str(size)))
	list.add_child(phone._make_id_line(hood.t("Online"), str(_online_members())))
	list.add_child(phone._make_id_line(hood.t("Your rank"), String(_gang.get("rank_name", ""))))
	list.add_child(phone._make_id_line(hood.t("You go by"), String(_gang.get("nick", ""))))
	if bool(_gang.get("nick_auto", false)):
		list.add_child(_dim(ui, hood.t("Pick your own gang nickname: the gang only ever sees you by it.")))
	for row: Dictionary in _gang.get("members", []):
		var me := bool(row.get("me", false))
		var online := bool(row.get("online", false))
		var rank := String(row.get("rank_name", ""))
		var name := String(row.get("name", ""))
		list.add_child(_Row.make(ui, &"star" if int(row.get("level", -1)) == 0 else &"person",
			name + (hood.t(" (you)") if me else ""), "%s, %s" % [rank, hood.t("online") if online else hood.t("offline")],
			hood.t("ONLINE") if online else hood.t("OFFLINE"), CHIP_GOOD if online else CHIP_GREY,
			Callable() if me else _open_member.bind(String(row.get("key", "")))))
	var texts = _texts()
	if texts != null and texts.has_method(&"open_gang"):
		var id := String(gang.get("id", ""))
		list.add_child(ui.button(hood.t("Gang chat"), func() -> void:
			_came_from(true)
			texts.open_gang(ui.phone, id)))
	list.add_child(ui.button(hood.t("Ranks (%d)") % _rank_rows().size(), _go.bind("gang_ranks")))
	list.add_child(ui.button(hood.t("Change your nickname"), _open_nick.bind("own", "")))
	if _can("invite"):
		list.add_child(ui.button(hood.t("Invite from Players"), _open_players))
	if bool(_gang.get("seized", false)):
		list.add_child(_dim(ui, hood.t("Not your phone: read only.")))
	elif leader:
		list.add_child(ui.button(_confirm_label("disband", hood.t("Disband the gang")), func() -> void:
			if _confirmed("disband"):
				_ask({"op": "disband"})))
	else:
		list.add_child(ui.button(_confirm_label("leave", hood.t("Leave the gang")), func() -> void:
			if _confirmed("leave"):
				_ask({"op": "leave"})))
	_gang_soon(ui, list)


## COMING SOON on the gang screen (J3, 2026-12-14): Territory left the phone's grid for the Vehicles app and waits
## here, next to the biggest gang at the Lucky 14, which waits on it (roadmap.gd "Territory"). Nothing asks the server.
const GANG_SOON := [
	["pin", "Territory", "Gangs hold districts of the city, and what they pay"],
	["crew", "The biggest gang", "Shown at the Lucky 14 once Territory is in"],
]


func _gang_soon(ui, list: VBoxContainer) -> void:
	list.add_child(_Row.section(ui, hood.t("COMING SOON"), hood.t("For gangs, later.")))
	for row: Array in GANG_SOON:
		var what: String = hood.t(row[1])
		list.add_child(_Row.make(ui, StringName(row[0]), what, hood.t(row[2]), hood.t("COMING SOON"), CHIP_GREY,
			func() -> void: hood.ui.toast(hood.t("%s is coming soon.") % what, 0)))


func _fill_member(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var row := _member_row(_member)
	if row.is_empty():
		_mode = "gang"
		_fill_gang(entry)
		return
	var name := String(row.get("name", ""))
	_file_head(phone, list, name)
	var level := int(row.get("level", -1))
	list.add_child(phone._make_id_line(hood.t("Rank"), String(row.get("rank_name", ""))))
	if level > 0:
		list.add_child(phone._make_id_line(hood.t("Level"), "%d of %d" % [level, _rank_rows().size()]))
	list.add_child(phone._make_id_line(hood.t("Status"), hood.t("Online") if bool(row.get("online", false)) \
		else hood.t("Offline")))
	# no Text button: that needs their real name, and the gang file never shows it. Call goes by key: the server
	# finds their phone and never sends the number.
	var key := _member
	if _calls() != null and not bool(row.get("me", false)):
		list.add_child(ui.button(hood.t("Call %s") % name, _call_gang.bind(key)))
	if bool(row.get("nick", false)):
		list.add_child(ui.button(hood.t("Change their nickname"), _open_nick.bind(key, "")))
	if bool(row.get("promote", false)):
		list.add_child(ui.button(hood.t("Promote to %s") % _level_name(level - 1), _ask.bind({"op": "promote",
			"key": key})))
	if bool(row.get("demote", false)):
		list.add_child(ui.button(hood.t("Demote to %s") % _level_name(level + 1), _ask.bind({"op": "demote",
			"key": key})))
	if int(_gang.get("level", -1)) == 0:
		list.add_child(ui.button(_confirm_label("leader", hood.t("Make %s") % _level_name(0)), func() -> void:
			if _confirmed("leader"):
				_ask({"op": "leader", "key": key})))
	if bool(row.get("kick", false)):
		list.add_child(ui.button(_confirm_label("kick", hood.t("Remove from the gang")), func() -> void:
			if _confirmed("kick"):
				_ask({"op": "kick", "key": key})))


## The name box, styled like the game's chat box (ui/hud_chat.gd `_field`): flat, the phone's font and colours. A
## LineEdit only for its look: not editable and never focused; _show_name writes the name into it (with a "_" caret
## while typing), and a tap on it starts typing.
func _name_box(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(0, 40)
	field.add_theme_font_override("font", UIThemeClassic.font_body())
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var page: Control = entry["page"]
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_name_typing(page)
			field.accept_event())
	entry["name_field"] = field
	list.add_child(phone._padded(field, 4, 6, 4, 4))


func _fill_create(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var price := int(_gang.get("price", 0))
	_name_box(entry)
	var rules: Label = phone._mono_label(hood.t("3 to 24 letters, numbers, spaces and - ' & .\nEnter: start it, Esc: stop typing"), 11, PhoneWindow.DIM)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(rules)
	var cash := GameState.cash_count()
	list.add_child(phone._make_id_line(hood.t("Costs"), "$%d" % price))
	list.add_child(phone._make_id_line(hood.t("Your cash"), "$%d" % cash))
	list.add_child(ui.button(hood.t("Next: your nickname"), _create))
	var note: Label = phone._mono_label(hood.t("The money is gone for good. You lead the gang as its Boss."), 11,
		PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	_show_name()


## "Start a gang": the name screen, typing at once.
func _open_create() -> void:
	_draft = _gang_draft
	_go("gang_create")
	_start_name_typing()


# ------------------------------------------------------------------ gang nicknames

## The nickname screen. purpose: "create" (then the gang starts), "accept" (gang: the invite's gang id), "own", or
## a member's key (the leader renames them).
func _open_nick(purpose: String, gang: String) -> void:
	_nick_for = purpose
	_nick_gang = gang
	if purpose == "own":
		_draft = String(_gang.get("nick", ""))
		if bool(_gang.get("nick_auto", false)):
			_draft = ""
	elif purpose == "create" or purpose == "accept":
		_draft = ""
	else:
		_draft = String(_member_row(purpose).get("name", ""))
	_go("nick")
	_start_name_typing()


func _fill_nick(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if _nick_for != "create" and _nick_for != "accept" and _nick_for != "own":
		_file_head(phone, list, String(_member_row(_nick_for).get("name", "")))
	_name_box(entry)
	var rules: Label = phone._mono_label(hood.t("2 to 20 letters, numbers, spaces and - ' & .\nEnter: save, Esc: stop typing"), 11, PhoneWindow.DIM)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(rules)
	var label: String = hood.t("Save the nickname")
	if _nick_for == "create":
		var price := int(_gang.get("price", 0))
		list.add_child(phone._make_id_line(hood.t("Gang"), _gang_draft))
		list.add_child(phone._make_id_line(hood.t("Costs"), "$%d" % price))
		label = hood.t("Start it ($%d)") % price
	elif _nick_for == "accept":
		list.add_child(phone._make_id_line(hood.t("Gang"), String((_gang.get("invite", {}) as Dictionary).get("name", ""))))
		label = hood.t("Join")
	list.add_child(ui.button(label, _send_nick))
	var note: Label = phone._mono_label(hood.t("The gang knows you only by this, never by your name. No two members share one."), 11, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	_show_name()


func _send_nick() -> void:
	var nick := _draft.strip_edges()
	match _nick_for:
		"create":
			_ask({"op": "create", "name": _gang_draft.strip_edges(), "nick": nick})
		"accept":
			_ask({"op": "accept", "gang": _nick_gang, "nick": nick})
		"own":
			_ask({"op": "nick", "key": "", "nick": nick})
		_:
			_ask({"op": "nick", "key": _nick_for, "nick": nick})


# ------------------------------------------------------------------ ranks

## Every rank, the leader first: who holds it, and its rights. Members open a rank to read it; the leader edits.
func _fill_ranks(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var edits := _can("ranks")
	list.add_child(_Row.make(ui, &"star", _level_name(0), hood.t("Always the top. Every right."), "1", CHIP_GOOD,
		_open_rank.bind(LEADER_RANK)))
	for rank: Dictionary in _rank_rows():
		list.add_child(_Row.make(ui, &"person", String(rank.get("name", "")), _rights_text(rank),
			"%d" % int(rank.get("size", 0)), CHIP_WHITE, _open_rank.bind(String(rank.get("id", "")))))
	var most := int(_gang.get("ranks_max", 5))
	if edits and _rank_rows().size() < most:
		list.add_child(ui.button(hood.t("Add a rank"), _open_rank_name.bind("")))
	var note: Label = phone._mono_label(hood.t("Top to bottom. New members get the lowest rank.") + (
		"\n" + hood.t("Up to %d ranks below the %s.") % [most, _level_name(0)] if edits else ""), 11, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)


## One rank's file: its place, members and rights; for the leader, the switches, rename, move and delete.
func _fill_rank(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	if _rank == LEADER_RANK:
		_fill_leader_rank(entry)
		return
	var rank := _rank_row(_rank)
	if rank.is_empty():
		_mode = "gang_ranks"
		_fill_ranks(entry)
		return
	var count := _rank_rows().size()
	var level := int(rank.get("level", 0))
	var id := String(rank.get("id", ""))
	_file_head(phone, list, String(rank.get("name", "")))
	list.add_child(phone._make_id_line(hood.t("Level"), "%d of %d" % [level, count]))
	list.add_child(phone._make_id_line(hood.t("Members"), str(int(rank.get("size", 0)))))
	_people_lines(phone, list, rank.get("people", []))
	if not _can("ranks"):
		list.add_child(phone._make_id_line(hood.t("Invite"), _yes(bool(rank.get("invite", false)))))
		list.add_child(phone._make_id_line(hood.t("Remove lower"), _yes(bool(rank.get("kick", false)))))
		list.add_child(phone._make_id_line(hood.t("Promote lower"), _yes(bool(rank.get("promote", false)))))
		return
	for perm: String in ["invite", "kick", "promote"]:
		var on := bool(rank.get(perm, false))
		list.add_child(_Row.make(ui, &"person", _perm_title(perm), hood.t("Tap to turn it off") if on \
			else hood.t("Tap to turn it on"), hood.t("ON") if on else hood.t("OFF"), CHIP_GOOD if on else CHIP_GREY,
			_ask.bind({"op": "rank_perm", "rank": id, "perm": perm, "on": not on})))
	list.add_child(ui.button(hood.t("Rename"), _open_rank_name.bind(id)))
	if level > 1:
		list.add_child(ui.button(hood.t("Move up"), _ask.bind({"op": "rank_move", "rank": id, "dir": -1})))
	if level < count:
		list.add_child(ui.button(hood.t("Move down"), _ask.bind({"op": "rank_move", "rank": id, "dir": 1})))
	if count > 1:
		list.add_child(ui.button(_confirm_label("rank_delete", hood.t("Delete the rank")), func() -> void:
			if _confirmed("rank_delete"):
				_ask({"op": "rank_delete", "rank": id})))
		var note: Label = phone._mono_label(hood.t("Its members move one rank down (up, if it is the lowest)."), 11,
			PhoneWindow.DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(note)


## The leader's title as a rank file: who holds it (by nickname); the leader renames it.
func _fill_leader_rank(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var top: Variant = _gang.get("leader", {})
	var people: Variant = (top as Dictionary).get("people", []) if top is Dictionary else []
	_file_head(phone, list, _level_name(0))
	list.add_child(phone._make_id_line(hood.t("Level"), hood.t("The top")))
	list.add_child(phone._make_id_line(hood.t("Rights"), hood.t("Every right")))
	_people_lines(phone, list, people)
	if _can("ranks"):
		list.add_child(ui.button(hood.t("Rename"), _open_rank_name.bind(LEADER_RANK)))


## Who holds a rank, one line each, by gang nickname (all the server sends).
func _people_lines(phone, list: VBoxContainer, people: Variant) -> void:
	if not people is Array or (people as Array).is_empty():
		list.add_child(phone._make_id_line(hood.t("Held by"), hood.t("Nobody")))
		return
	for nick: Variant in people:
		list.add_child(phone._make_id_line(hood.t("Held by"), String(nick)))


## The rank name screen: a new rank (_naming "") or a new name for one.
func _fill_rank_name(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	_name_box(entry)
	var rules: Label = phone._mono_label(hood.t("2 to 16 letters, numbers, spaces and - ' & .\nEnter: save, Esc: stop typing"), 11, PhoneWindow.DIM)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(rules)
	list.add_child(ui.button(hood.t("Add the rank") if _naming == "" else hood.t("Save the name"), _send_rank_name))
	if _naming == "":
		var note: Label = phone._mono_label(hood.t("It goes at the bottom: new members get it."), 11, PhoneWindow.DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(note)
	_show_name()


func _open_rank(id: String) -> void:
	_rank = id
	_go("gang_rank")


## The rank name screen, typing at once. id: the rank to rename, "" for a new rank.
func _open_rank_name(id: String) -> void:
	_naming = id
	_rank = id
	_draft = String(_rank_row(id).get("name", "")) if id != "" else ""
	if id == LEADER_RANK:
		_draft = _level_name(0)
	_go("rank_name")
	_start_name_typing()


func _send_rank_name() -> void:
	if _naming == "":
		_ask({"op": "rank_add", "name": _draft.strip_edges()})
	else:
		_ask({"op": "rank_rename", "rank": _naming, "name": _draft.strip_edges()})


## The gang's ranks from the last gang_state, top first: [{id, name, level, invite, kick, promote, size}].
func _rank_rows() -> Array:
	var rows: Variant = _gang.get("ranks", [])
	return rows if rows is Array else []


## Is there such a rank? (LEADER_RANK, the leader's title, always is.)
func _rank_exists(id: String) -> bool:
	return id == LEADER_RANK or not _rank_row(id).is_empty()


func _rank_row(id: String) -> Dictionary:
	for row: Variant in _rank_rows():
		if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
			return row
	return {}


## The rank name at a level (0: the leader's title, "Boss" in new gangs).
func _level_name(level: int) -> String:
	if level == 0:
		var title := String(_gang.get("leader_name", ""))
		return title if title != "" else hood.t("Leader")
	for row: Variant in _rank_rows():
		if row is Dictionary and int((row as Dictionary).get("level", 0)) == level:
			return String((row as Dictionary).get("name", ""))
	return ""


## May I do this (invite, kick, promote, ranks)? The server checks again.
func _can(what: String) -> bool:
	var can: Variant = _gang.get("can", {})
	return can is Dictionary and bool((can as Dictionary).get(what, false))


func _rights_text(rank: Dictionary) -> String:
	var parts: Array[String] = []
	if bool(rank.get("invite", false)):
		parts.append(hood.t("invite"))
	if bool(rank.get("kick", false)):
		parts.append(hood.t("remove"))
	if bool(rank.get("promote", false)):
		parts.append(hood.t("promote"))
	if parts.is_empty():
		return hood.t("No extra rights")
	var text := ", ".join(parts)
	return text.substr(0, 1).to_upper() + text.substr(1)


func _perm_title(perm: String) -> String:
	match perm:
		"invite":
			return hood.t("Can invite")
		"kick":
			return hood.t("Can remove lower ranks")
		_:
			return hood.t("Can promote lower ranks")


func _yes(on: bool) -> String:
	return hood.t("Yes") if on else hood.t("No")


func _typing_screen() -> bool:
	return _mode in ["gang_create", "rank_name", "nick", "dial", "friend_add"]


# ------------------------------------------------------------------ gang and rank name typing (parts/phone_keys.gd)

func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _name_typing() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


## Typing on the name screen. page: the page it is typed on (typing stops once it is off screen); null: the one
## showing now.
func _start_name_typing(page: Control = null) -> void:
	if not _typing_screen():
		return
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		_status = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_refresh(true)
		return
	if page == null:
		for entry: Dictionary in _pages:
			if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
				page = entry["page"]
				break
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, _name_key, page)
	_show_name()


func _stop_name_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if someone else (Texts) is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_show_name()


## One key typed: Enter moves on from the gang name, sends the rank name or the nickname; Esc stops typing; the rest
## edits.
func _name_key(event: InputEventKey) -> void:
	var keys = _keys()
	var gang_screen := not _mode in ["dial", "friend_add"]
	if not _typing_screen() or (gang_screen and not net.feature_on(FEATURE)) or keys == null or not is_instance_valid(keys):
		_stop_name_typing()
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_name_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			if _mode == "dial":
				_call_number(_draft)
			elif _mode == "friend_add":
				_friend_enter()
			elif _mode == "rank_name":
				_send_rank_name()
			elif _mode == "nick":
				_send_nick()
			else:
				_create()
			return
	var most := NAME_MAX
	if _mode == "rank_name":
		most = RANK_NAME_MAX
	elif _mode == "nick":
		most = NICK_MAX
	elif _mode == "dial" or (_mode == "friend_add" and _friend_step == "number"):
		most = TO_MAX
	elif _mode == "friend_add":
		most = CONTACT_NAME_MAX
	var typed: String = keys.edit(_draft, event, most)
	if typed != _draft:
		_draft = typed
		_show_name()


## Write the name into every built name box: a "_" caret and a brighter outline while typing.
func _show_name() -> void:
	var typing := _name_typing()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	box.set_border_width_all(1)
	box.content_margin_left = 8
	box.content_margin_right = 8
	for entry: Dictionary in _pages:
		var found: Variant = entry.get("name_field")
		if found == null or not is_instance_valid(found):
			continue
		var field: LineEdit = found
		field.text = _draft + ("_" if typing else "")
		if _mode == "dial":
			field.placeholder_text = hood.t("A number or a name") if typing else hood.t("Tap here or use the keys")
		elif _mode == "friend_add" and _friend_step == "number":
			field.placeholder_text = hood.t("555-0142") if typing else hood.t("Tap here to type a number")
		elif _mode == "friend_add":
			field.placeholder_text = hood.t("Their name") if typing else hood.t("Tap here to type a name")
		elif _mode == "rank_name":
			field.placeholder_text = hood.t("Rank name") if typing else hood.t("Tap here to type a rank name")
		elif _mode == "nick":
			field.placeholder_text = hood.t("Gang nickname") if typing else hood.t("Tap here to type a nickname")
		else:
			field.placeholder_text = hood.t("Gang name") if typing else hood.t("Tap here to type a gang name")
		for state: String in ["normal", "read_only", "focus"]:
			field.add_theme_stylebox_override(state, box)


## The gang name is typed: on to the nickname screen (the server starts the gang from there, with both).
func _create() -> void:
	var name := _draft.strip_edges()
	if name.length() < 3:
		_status = hood.t("Type the gang's name first: 3 to 24 characters.")
		_refresh(true)
		return
	_gang_draft = name
	_open_nick("create", "")


func _open_member(key: String) -> void:
	_member = key
	_go("gang_member")


func _member_row(key: String) -> Dictionary:
	for row: Dictionary in _gang.get("members", []):
		if String(row.get("key", "")) == key:
			return row
	return {}


func _online_members() -> int:
	return (_gang.get("members", []) as Array).filter(func(r) -> bool: return bool(r.get("online", false))).size()


# ------------------------------------------------------------------ players

func _fill_players(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if _people.is_empty():
		list.add_child(_dim(ui, hood.t("Nobody else is in town.")))
		return
	var mine := _my_gang_id()
	for row: Dictionary in _people:
		var peer := int(row.get("peer", 0))
		if not bool(row.get("known", false)):
			list.add_child(_Row.make(ui, &"person", "???", hood.t("You have not met yet"), hood.t("STRANGER"),
				CHIP_GREY, _open_player.bind(peer)))
			continue
		var gang_id := String(row.get("gang", ""))
		var chip: String = hood.t("ONLINE")
		var colour := CHIP_WHITE
		if gang_id != "" and gang_id == mine:
			chip = hood.t("YOUR GANG")
			colour = CHIP_GOOD
		elif gang_id != "":
			chip = hood.t("GANG")
			colour = CHIP_RANGE
		list.add_child(_Row.make(ui, &"person", String(row.get("name", "")),
			_gang_name(gang_id) if gang_id != "" else hood.t("No gang"), chip, colour, _open_player.bind(peer)))


func _fill_player(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var row := _person(_peer)
	if row.is_empty():
		_status = hood.t("They left town.")
		_mode = "players"
		_fill_players(entry)
		return
	var known := bool(row.get("known", false))
	var name := String(row.get("name", "")) if known else "???"
	var gang_id := String(row.get("gang", ""))
	_file_head(phone, list, name)
	if known:
		list.add_child(phone._make_id_line(hood.t("Gang"), _gang_name(gang_id) if gang_id != "" else hood.t("None")))
		_text_button(ui, list, name)
		_call_button(ui, list, name)
	else:
		list.add_child(phone._make_id_line(hood.t("Met"), hood.t("Not yet")))
		var note: Label = phone._mono_label(hood.t("Shake hands to learn their name."), 11, PhoneWindow.DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(note)
	if _can("invite") and gang_id == "" and not (_gang.get("gang", {}) as Dictionary).is_empty():
		var peer := _peer
		list.add_child(ui.button(hood.t("Invite to %s") % String((_gang.get("gang", {}) as Dictionary).get("name", "")),
			_ask.bind({"op": "invite", "peer": peer})))


func _open_players() -> void:
	_go("players")
	net.request("contacts_players", {})


func _open_player(peer: int) -> void:
	_peer = peer
	_go("player")
	net.request("contacts_players", {})


## The row of an online player from the server's list for me, or {} if they left.
func _person(peer: int) -> Dictionary:
	for row: Variant in _people:
		if row is Dictionary and int((row as Dictionary).get("peer", 0)) == peer:
			return row
	return {}


func _gang_name(id: String) -> String:
	var gangs: Variant = net.shared("gangs", {})
	if gangs is Dictionary and (gangs as Dictionary).get(id) is Dictionary:
		return String((gangs as Dictionary)[id].get("name", id))
	return id


func _my_gang_id() -> String:
	return String((_gang.get("gang", {}) as Dictionary).get("id", ""))


# ------------------------------------------------------------------ helpers

func _ask(data: Dictionary) -> void:
	_status = hood.t("Asking around...")
	if not net.request("gang", data):
		_status = hood.t("Not connected to an RP server.")
	_refresh(true)


## Before opening Texts: Back there comes back to this screen of Contacts (phone_layout.gd came_from). `first`: a
## conversation opened straight from here, so Back returns here at once rather than to the Texts inbox.
func _came_from(first: bool) -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and layout.has_method(&"came_from"):
		layout.call(&"came_from", APP_ID, TEXTS_APP, _go.bind(_mode), first)


## The texts app (views/texts.gd), or null while it is missing or `messages` is off.
func _texts():
	if not net.feature_on(TEXTS_FEATURE) or not Engine.has_meta(TEXTS_META):
		return null
	var texts = Engine.get_meta(TEXTS_META)
	return texts if is_instance_valid(texts) else null


func _text_button(ui, list: VBoxContainer, name: String) -> void:
	if name == "???":
		return   # a stranger: no name to text
	var texts = _texts()
	if texts != null and texts.has_method(&"open_thread"):
		list.add_child(ui.button(hood.t("Text %s") % name.get_slice(" ", 0), func() -> void:
			_came_from(true)
			texts.open_thread(ui.phone, name)))


## CALL in a player's file: views/calls.gd (`Engine.get_meta(&"hood_rp_calls")`), only while calls are on. The server
## resolves the name like a text (people you know).
func _call_button(ui, list: VBoxContainer, name: String) -> void:
	if name == "???" or not Engine.has_meta(&"hood_rp_calls"):
		return
	var calls = Engine.get_meta(&"hood_rp_calls")
	if not is_instance_valid(calls) or not calls.has_method(&"dial") or not bool(calls.call(&"available")):
		return
	list.add_child(ui.button(hood.t("Call %s") % name.get_slice(" ", 0), func() -> void: calls.dial(name)))


## Destructive actions take two taps.
func _confirmed(action: String) -> bool:
	if _confirm == action:
		_confirm = ""
		return true
	_confirm = action
	_status = hood.t("Tap again to confirm.")
	_refresh(true)
	return false


func _confirm_label(action: String, text: String) -> String:
	return hood.t("Tap again: %s") % text if _confirm == action else text


## A contact file's head, as phone_window.gd `_make_dossier`: the name in capitals, then a rule.
func _file_head(phone, list: VBoxContainer, text: String) -> void:
	var name_l: Label = phone._mono_label(text.to_upper(), 16, PhoneWindow.FG)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_child(name_l)
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	list.add_child(rule)


func _dim(ui, text: String) -> Control:
	var l: Label = ui.phone._mono_label(text, 14, PhoneWindow.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return ui.phone._padded(l, 4, 8, 4, 4)
