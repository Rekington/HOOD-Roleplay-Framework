extends Node
## Contacts app on the in-game phone. On HOOD RP servers it takes the place of the vanilla Messages app
## (views/phone_layout.gd). Built from the phone kit (views/phone_row.gd, docs/phone_kit.md, J55): one header a screen,
## tight rows with the number or state on the right, no subtext, one screen back at a time.
## Calling lives here (2026-12-10; Texts keeps only text threads). The home screen, in this order (SECTIONS after the Snap
## phone row):
##   1. Recent: every call and text of THIS phone, newest first, no grouping (`contacts_recent`). Names as saved on
##      this phone, else the number. Kept per phone on the server (the phone's line), so a stolen or handed over phone
##      shows its own history. Tap: a number's file (Call, Texts, Save), a gang member (calls them), a Kastel line.
##   2. Your Friends: the numbers saved on this phone (the texts module's contacts, `text_contacts`), also per phone:
##      whoever holds it sees who was on it and the texts with them. Add a number, rename, forget, call, text.
##   3. Your Gang: the gang screen (feature `gangs`): members ONLY by gang nickname (phones get stolen), ranks,
##      invites, nicknames. A member's file has Call: `call_dial {gang: key}`, the server finds their phone and the
##      number never reaches this client (views/calls.gd dial_gang). The boss puts the gang in the gang directory here, or
##      takes it out. Rivals (pacts) and History are drawn by views/gang_deals.gd on this page, front cards (and the gangs
##      whose card you carry, a home row of its own) by views/front_cards.gd. Last, coming soon:
##      Territory and the biggest gang (GANG_SOON, read only); with the switch `territory` on both are rows of their own.
##   4. KASTEL Network: the network's thread (`kastel_thread`), only the messages it really sent, with the open
##      step's reply options, questions and tour settings (`kastel_reply {option}`); the starter quest runs on it (server
##      modules/kastel_guide.gd). With the switch `questlines` (server modules/questlines.gd, docs/questlines.md) it also shows
##      the open stage of the path (`goals`), and Call while the server says KASTEL picks up (`quest_rows` {desk, call}). After
##      the firmware come rows of their own for The Guide and, on the Police path, The Desk Sergeant: the same screen on
##      their threads (`quest_guide`, `quest_desk` {}, and `quest_guide_reply`, `quest_desk_reply` {option}).
##   5. KASTEL Detection Firmware: call it (views/calls.gd dial_firmware) and it answers in character with how many
##      people are in the city; the last answer stays on its screen.
##   Then: Gang directory, Dial a number (the dial pad), Messages (Texts) and My police record.
##   Gang directory (J55, 2026-12-16): the gangs that chose to be public, by name with the number to call, nothing else
##   (`gang_directory`, server modules/gangs.gd). Each player turns it on or off for themselves on its screen.
##   Calling the police is in Services (views/stats.gd). My police record opens the Police app, the only way to it without
##   an officer's phone: pay tickets, see your record, join the force. An officer has the Police icon and no such row.
##   The Players row (how many were online) is gone since v0.2.105: how busy the city is comes from calling the
##   firmware. The players list itself is still there for inviting to a gang (gang screen > Invite).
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
## `open_inbox(phone)`, `open_my_phone(phone)` (the Snap phone row: snapping the phone, or getting your own) and, if
## it has gang threads, `open_gang(phone, gang_id)`. Calls:
## `Engine.get_meta(&"hood_rp_calls")` (views/calls.gd), hidden while calls are off.
##
## Requests: `gang` {op, ...}, `contacts_players` {}, `contacts_recent` {}, `gang_directory` {on?}, `text_contacts` {},
## `text_contact` {with, name}, `kastel_thread` {}, `kastel_reply` {option}; call_dial through views/calls.gd.
## Replies: `gang_state`, `gang_result` {ok, reason}, `contacts_players` {players: [{peer, name, known, gang}]},
## `contacts_recent` {ok, line, rows, reason}, `text_contacts` {line, contacts}, `text_result`, `kastel_thread`
## {ok, msgs, options, owner, done, reason}, `text_new`, `gang_directory` {ok, on, gangs: [{name, number}], reason}. The
## server decides everything.
##
## Game pieces read on the client: GameState.cash_count (gang price screen), GameState.clock.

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
const KASTEL_SECTIONS := ["kastel", "guide", "firmware"]
const KASTEL_LINE := "KASTEL"            # server modules/texts.gd KASTEL_LINE
const FIRMWARE_LINE := "KDF"             # server modules/calls.gd FIRMWARE_LINE
const KASTEL_FEATURE := "kastel_network"
const GUIDE_LINE := "KASTEL_GUIDE"       # server modules/texts.gd GUIDE_LINE
const DESK_LINE := "DESK"                # server modules/texts.gd DESK_LINE
const QUESTS_FEATURE := "questlines"
const TO_MAX := 41                       # a number, or "First Last" (views/texts.gd TO_MAX)
const CONTACT_NAME_MAX := 24             # server modules/texts.gd CONTACT_NAME_MAX
const DIAL_KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "-", "0", "<"]
const MISSED_CODES := ["missed", "no_answer", "no_phone", "declined", "busy", "declined_self"]
const BUBBLE_MINE := Color(0.92, 0.92, 0.86)
const BUBBLE_THEIRS := Color(0.0, 0.0, 0.0)
const BUBBLE_W := 220.0                  # the widest a message's text gets
## The colours of a state, on the right of a row.
const CHIP_RANGE := Color(0.98, 0.80, 0.16)
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.62, 0.62, 0.58)
## What else finds a home row in the quick search (views/phone_search.gd).
const SEARCH_WORDS := {"myphone": "my number break", "directory": "gangs public call", "friends": "saved numbers",
	"recent": "calls texts missed"}

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, list, status, status_box, head}
## home, recent, friends, friend_add, number, kastel, guide, desk, firmware, directory, dial, gang, gang_members, gang_member,
## gang_create, gang_ranks, gang_rank, rank_name, nick, players, player, sure (ask_sure), and the screens of views/gang_deals.gd,
## territory.gd and front_cards.gd (MODES)
var _mode := "home"
var _status := ""
var _confirm := ""    # the action waiting for a second tap
var _question := {}   # sure: {title, lines, yes: Callable, offer, from: the screen it was asked on}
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
var _guide := {}               # the last quest_guide, the same shape
var _desk := {}                # the last quest_desk, the same shape
var _quest_rows := {}          # the last quest_rows
var _kastel_menu := ""         # kastel, guide, desk: "" the thread, "ask", "ask:<group>" or "set" (the menus under it)
var _token := RegEx.create_from_string("[{](key|game):([a-z0-9_]+)[}]")
var _firmware := {}            # the firmware's last answer: {text, count}
var _file := {}                # number: {with, name, saved, gang (from the gang directory)}
var _file_from := "recent"     # the screen a number's file was opened from
var _friend_step := "number"   # friend_add: "number", then "name"
var _friend_number := ""       # friend_add: the number typed (or the file's)
var _kastel_only := false      # the Lucky 14 (another view): only the Kastel sections
var _directory := {}           # the last gang_directory
var _hooked_calls := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	# Registered at load, like every phone app: the phone builds its grid once. views/phone_layout.gd owns the icons.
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
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(_on_shared_changed)
	net.on("gang_state", _on_gang_state)
	net.on("gang_result", _on_gang_result)
	net.on("contacts_players", _on_players)
	net.on("contacts_recent", _on_recent)
	net.on("text_contacts", _on_friends)
	net.on("text_result", _on_text_result)
	net.on("kastel_thread", _on_kastel)
	net.on("quest_guide", _on_helper.bind("guide"))
	net.on("quest_desk", _on_helper.bind("desk"))
	net.on("quest_rows", _on_quest_rows)
	net.on("text_new", _on_text_new)
	net.on("gang_directory", _on_directory)
	_add_to_search.call_deferred()
	_hook_layout.call_deferred()   # after every view's setup: phone_layout.gd may load after this one


# ------------------------------------------------------------------ police phone

## A police phone (phone_layout.gd police_phone, asked 2026-12-11): no KASTEL Network row or thread, no Your Gang
## section, no gang directory and no Kastel rows in Recent, on duty and off. The firmware (a line counter) stays.
## With `questlines` on the Guide is hidden too, and the firmware goes: the Desk Sergeant is there instead.
const POLICE_HIDDEN_ROWS := ["kastel", "gang", "directory"]
const POLICE_HIDDEN_MODES := ["kastel", "directory", "gang", "gang_members", "gang_member", "gang_create", "gang_ranks",
	"gang_rank", "rank_name", "nick", "rivals", "rivals_in", "rival", "rival_ask", "rival_harbour", "gang_log", "gang_log_in",
	"turf", "turf_supply", "turf_mine", "turf_claim", "turf_city", "turf_group", "turf_area",
	"turf_building", "turf_floor", "turf_garages",
	"hqs", "hq_site", "hq_lease", "sure", "fronts", "front_name", "front_print", "front_list", "front_who",
	"front_one", "cards", "card", "hired", "hired_pay", "hired_one", "hired_where", "hired_area"]


## Rows and screens a police phone hides now.
func _hidden_for_police(id: String) -> bool:
	if id in ["guide", "firmware"]:
		return net.feature_on(QUESTS_FEATURE)
	return POLICE_HIDDEN_ROWS.has(id) or POLICE_HIDDEN_MODES.has(id)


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
	return s in KASTEL_SECTIONS or s.to_upper() in [KASTEL_LINE, GUIDE_LINE, FIRMWARE_LINE]


## Only the Kastel sections (the Lucky 14 downstairs), or everything again.
func set_kastel_only(on: bool) -> void:
	if _kastel_only == on:
		return
	_kastel_only = on
	if on and not _mode in ["home", "kastel", "guide", "firmware"]:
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
	var top: Control = _Row.header(hood.t("Contacts"))
	page.add_child(top)
	var status_box := MarginContainer.new()
	status_box.name = "Status"
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		status_box.add_theme_constant_override(side, int(_Row.MARGIN))
	status_box.add_theme_constant_override("margin_top", int(_Row.ROW_GAP))
	status_box.visible = false
	var status: Label = _Row.para("", PhoneWindow.FG, true)
	status_box.add_child(status)
	page.add_child(status_box)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "status_box": status_box, "head": top}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_go("home")
	_ask_server()
	_ask_lists()


func _on_back(_page: Control, _phone) -> bool:
	match _mode:
		"kastel", "guide", "desk":
			if _kastel_menu_rows().is_empty():
				_go("home")
			else:   # a question steps back to the groups, a menu to the thread
				_kastel_open_menu("ask" if _kastel_menu.begins_with("ask:") else "")
		"gang", "recent", "friends", "firmware", "directory", "dial":
			_go("home")
		"citizens":
			_go("friends")
		"number":
			_go(_file_from)
			_ask_lists()
		"friend_add":
			if not _file.is_empty():
				_go("number")
			else:
				_go("friends")
				_ask_lists()
		"gang_members", "gang_create", "gang_ranks", "players":
			_go("gang")
		"sure":
			_answer(false)
		"gang_member":
			_go("gang_members")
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
			var other = _other_view()
			if other == null:
				return false
			_go(other.back(_mode))
	return true


func _on_active_changed(_on: bool) -> void:
	_gang = {}
	_people = []
	_recent = []
	_recent_asked = false
	_friends = []
	_kastel = {}
	_guide = {}
	_desk = {}
	_quest_rows = {}
	_firmware = {}
	_directory = {}
	_file = {}
	_kastel_only = false
	_go("home")
	if net.active:
		_ask_server()


func _on_shared_changed(key: String, _value: Variant) -> void:
	if key == "features":
		if net.feature_on(FEATURE) and _gang.is_empty():
			_ask_server()
	if key in ["features", "gangs"] and not _typing_screen():
		_refresh()


func _on_gang_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var had_invite := not (_gang.get("invite", {}) as Dictionary).is_empty()
	_gang = data
	if _deals() != null:
		_deals().gang_is("" if bool(_gang.get("seized", false)) else _my_gang_id())
	if _turf() != null:
		_turf().gang_is("" if bool(_gang.get("seized", false)) else _my_gang_id())
	if _hired() != null:
		_hired().gang_is("" if bool(_gang.get("seized", false)) else _my_gang_id())
	if _fronts() != null:
		_fronts().ask_state()
	if _mode == "gang_member" and _member_row(_member).is_empty():
		_mode = "gang_members"
	if _mode == "gang_members" and (_gang.get("gang", {}) as Dictionary).is_empty():
		_mode = "gang"
	if _mode == "gang_create" and not (_gang.get("gang", {}) as Dictionary).is_empty():
		_mode = "gang"
	if _mode in ["gang_ranks", "gang_rank", "rank_name", "sure"] and (_gang.get("gang", {}) as Dictionary).is_empty():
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
	if net.feature_on(QUESTS_FEATURE):
		net.request("quest_rows", {})
	if net.feature_on(FEATURE):
		net.request("gang_directory", {})
		if _deals() != null:
			_deals().ask_state()
		if _turf() != null:
			_turf().ask_state()
	if _fronts() != null:   # a shop's card works without gangs
		_fronts().ask_state()


# ------------------------------------------------------------------ drawing

func _go(mode: String) -> void:
	_kastel_menu = ""
	_mode = mode
	_status = ""
	_confirm = ""
	if mode != "sure":
		_question = {}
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
	if _hidden_for_police(_mode) and police_phone():
		_mode = "home"   # a police phone has no Kastel thread or gang screens
	if _kastel_only and not _mode in ["home", "kastel", "guide", "firmware"]:
		_mode = "home"
	if _mode == "sure" and _question.is_empty():
		_mode = "gang"
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if not net.active:
		_say(entry, hood.t("Contacts work on HOOD RP servers only."))
		return
	if _mode in ["gang", "gang_members", "gang_member", "gang_create", "gang_ranks", "gang_rank", "rank_name", "nick",
			"directory", "sure"] and not net.feature_on(FEATURE):
		_Row.set_header(entry["head"], _screen_title())
		_say(entry, hood.t("Gangs are switched off on this server."))
		return
	var other = _other_view()
	if other != null:
		_mode = other.settle(self, _mode)
	match _mode:
		"recent":
			_fill_recent(entry)
		"friends":
			_fill_friends(entry)
		"citizens":
			_fill_citizens(entry)
		"friend_add":
			_fill_friend_add(entry)
		"number":
			_fill_number(entry)
		"kastel", "guide", "desk":
			_fill_kastel(entry)
		"firmware":
			_fill_firmware(entry)
		"directory":
			_fill_directory(entry)
		"dial":
			_fill_dial(entry)
		"nick":
			_fill_nick(entry)
		"gang":
			_fill_gang(entry)
		"sure":
			_fill_sure(entry)
		"gang_members":
			_fill_members(entry)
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
		"players":
			_fill_players(entry)
		"player":
			_fill_player(entry)
		_:
			if other != null and other.has_mode(_mode):
				other.fill(self, entry, _mode)
			else:
				_fill_home(entry)
	# last: a screen whose subject is gone falls back to the one before it
	_Row.set_header(entry["head"], _screen_title())
	_say(entry, _status)


## The header of the screen that shows: what it is, or who or what it is about.
func _screen_title() -> String:
	match _mode:
		"recent":
			return hood.t("Recent")
		"friends":
			return hood.t("Your Friends")
		"citizens":
			return hood.t(_citizens_word())
		"friend_add":
			return hood.t("Save a number")
		"number":
			return String(_file.get("name", _file.get("with", "")))
		"kastel", "guide", "desk":
			if _kastel_menu == "set":
				return _settings_title()
			if _kastel_menu != "":
				return hood.t("Ask a question")
			if _mode == "desk":
				return hood.t("The Desk Sergeant")
			return hood.t("The Guide") if _mode == "guide" else hood.t("KASTEL Network")
		"firmware":
			return hood.t("KASTEL Detection Firmware")
		"directory":
			return hood.t("Gang directory")
		"dial":
			return hood.t("Dial a number")
		"gang":
			var gang := String((_gang.get("gang", {}) as Dictionary).get("name", ""))
			return gang if gang != "" else String(hood.t("Your Gang"))
		"sure":
			return String(_question.get("title", ""))
		"gang_members":
			return hood.t("Members")
		"gang_member":
			return String(_member_row(_member).get("name", ""))
		"gang_create":
			return hood.t("Start a gang")
		"gang_ranks":
			return hood.t("Ranks")
		"gang_rank":
			return _level_name(0) if _rank == LEADER_RANK else String(_rank_row(_rank).get("name", ""))
		"rank_name":
			return hood.t("New rank") if _naming == "" else hood.t("Rename the rank")
		"nick":
			return hood.t("Gang nickname")
		"players":
			return hood.t("Players")
		"player":
			var row := _person(_peer)
			return String(row.get("name", "")) if bool(row.get("known", false)) else "???"
	if _other_view() != null:
		return _other_view().title(_mode)
	return hood.t("Contacts")


## The Rivals and History screens (views/gang_deals.gd), null when that view is missing.
func _deals():
	var found: Variant = Engine.get_meta(&"hood_rp_gang_deals") if Engine.has_meta(&"hood_rp_gang_deals") else null
	return found if found is Object and is_instance_valid(found) else null


## The Territory screens (views/territory.gd), null when that view is missing.
func _turf():
	var found: Variant = Engine.get_meta(&"hood_rp_territory") if Engine.has_meta(&"hood_rp_territory") else null
	return found if found is Object and is_instance_valid(found) else null


## The screens of hired people (parts/gang_people.gd), null when that part is missing.
func _hired():
	var found: Variant = Engine.get_meta(&"hood_rp_gang_people") if Engine.has_meta(&"hood_rp_gang_people") else null
	return found if found is Object and is_instance_valid(found) else null


## The front card screens (views/front_cards.gd), null when that view is missing.
func _fronts():
	var found: Variant = Engine.get_meta(&"hood_rp_front_cards") if Engine.has_meta(&"hood_rp_front_cards") else null
	return found if found is Object and is_instance_valid(found) else null


## The view that draws the screen _mode is on, null when it is one of this file's own.
func _other_view():
	for view in [_deals(), _turf(), _fronts(), _hired()]:
		if view != null and view.has_mode(_mode):
			return view
	return null


## The line under the header: what just happened, or what went wrong. Not there when there is nothing to say.
func _say(entry: Dictionary, text: String) -> void:
	(entry["status"] as Label).text = text
	(entry["status_box"] as Control).visible = text != ""


## One row of the kit on this page.
func _line(entry: Dictionary, title: String, value := "", colour := CHIP_WHITE, press := Callable(), detail := "") -> Control:
	var row: Control = _Row.row(title, value, colour, press, detail)
	(entry["list"] as VBoxContainer).add_child(row)
	return row


## One full width button of the kit on this page.
func _act(entry: Dictionary, text: String, press: Callable, colour := CHIP_WHITE) -> Button:
	var btn: Button = _Row.action(text, press, colour)
	(entry["list"] as VBoxContainer).add_child(btn)
	return btn


## A button that breaks something for good: red, the press last so a lambda fits.
func _danger(entry: Dictionary, text: String, press: Callable) -> Button:
	return _act(entry, text, press, CHIP_BAD)


## A line of plain dim text on this page: a rule, or why a screen is empty.
func _note(entry: Dictionary, text: String) -> Label:
	var l: Label = _Row.para(text, PhoneWindow.DIM)
	(entry["list"] as VBoxContainer).add_child(l)
	return l


func _fill_home(entry: Dictionary) -> void:
	for row: Dictionary in _home_entries():
		_line(entry, String(row["title"]), String(row["value"]), row["colour"], row["press"])
	if _kastel_only:
		_note(entry, hood.t("No service: only the Kastel network reaches you down here."))


## The home rows in order: the five SECTIONS, then the extras. [{id, title, value, colour, press}]. The ids are the
## quick search's (_search_rows) and stay as they are.
func _home_entries() -> Array:
	var rows: Array = []
	rows.append({"id": "recent", "title": hood.t("Recent"), "value": "", "colour": CHIP_WHITE, "press": _open_recent})
	rows.append({"id": "friends", "title": hood.t("Your Friends"), "value": str(_friends.size()), "colour": CHIP_GREY,
		"press": _open_friends})
	var gang: Dictionary = _gang.get("gang", {})
	var invite: Dictionary = _gang.get("invite", {})
	var value: String = hood.t("None")
	var colour := CHIP_GREY
	if not net.feature_on(FEATURE):
		value = hood.t("Off")
	elif bool(_gang.get("police", false)):
		value = hood.t("Not for police")
	elif not gang.is_empty():
		value = String(_gang.get("rank_name", ""))
		colour = CHIP_GOOD
	elif not invite.is_empty():
		value = hood.t("Invite")
		colour = CHIP_RANGE
	rows.append({"id": "gang", "title": hood.t("Your Gang"), "value": value, "colour": colour, "press": _go.bind("gang")})
	var waiting := int(_kastel.get("unread", 0))
	rows.append({"id": "kastel", "title": hood.t("KASTEL Network"),
		"value": hood.t("%d new") % waiting if waiting > 0 else "", "colour": CHIP_GOOD, "press": _open_kastel})
	rows.append({"id": "firmware", "title": hood.t("KASTEL Detection Firmware"), "value": hood.t("Call"),
		"colour": CHIP_RANGE, "press": _go.bind("firmware")})
	if net.feature_on(QUESTS_FEATURE):
		var hints := int(_guide.get("unread", 0))
		rows.append({"id": "guide", "title": hood.t("The Guide"),
			"value": hood.t("%d new") % hints if hints > 0 else "", "colour": CHIP_GOOD, "press": _open_helper.bind("guide")})
		if bool(_quest_rows.get("desk", false)):
			var notes := int(_desk.get("unread", 0))
			rows.append({"id": "desk", "title": hood.t("The Desk Sergeant"),
				"value": hood.t("%d new") % notes if notes > 0 else "", "colour": CHIP_GOOD, "press": _open_helper.bind("desk")})
	# the rest
	if net.feature_on(FEATURE):
		var on := bool(_directory.get("on", true))
		rows.append({"id": "directory", "title": hood.t("Gang directory"),
			"value": str(_listed_gangs().size()) if on else String(hood.t("Off")), "colour": CHIP_GREY, "press": _open_directory})
	if _fronts() != null:
		rows.append_array(_fronts().home_rows())
	if police_phone():
		rows = rows.filter(func(r: Dictionary) -> bool: return not _hidden_for_police(String(r["id"])))
	var this_phone := _this_phone_row()
	if _kastel_only:
		var kept := rows.filter(func(r: Dictionary) -> bool: return KASTEL_SECTIONS.has(String(r["id"])))
		if not this_phone.is_empty():
			kept.append(this_phone)   # snapping is your own hands, not the network: it works downstairs too
		return kept
	rows = rows.filter(_shown_row)   # F12.1: what the player hid (never downstairs, never calls or texts)
	if _calls() != null:
		rows.append({"id": "dial", "title": hood.t("Dial a number"), "value": "", "colour": CHIP_WHITE, "press": _open_dial})
	var texts = _texts()
	if texts != null and texts.has_method(&"open_inbox"):
		var unread := int(texts.unread()) if texts.has_method(&"unread") else 0
		rows.append({"id": "messages", "title": hood.t("Messages"), "value": hood.t("%d new") % unread if unread > 0 else "",
			"colour": CHIP_GOOD, "press": _open_messages})
	# The Police app without an officer's phone: tickets, your record, joining. Nothing else on the phone leads there.
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and not police_phone() and layout.app_ready("hood_rp_police"):
		rows.append({"id": "police", "title": hood.t("My police record"), "value": "", "colour": CHIP_WHITE,
			"press": func() -> void: layout.open_from(_phone_of_pages(), APP_ID, "hood_rp_police")})
	if not this_phone.is_empty():
		rows.push_front(this_phone)   # at the top, where a player looks for it (G9)
	return rows


## F12.1 (parts/phone_settings.gd): a row the player hid stays away, unless something waits there for them.
func _shown_row(r: Dictionary) -> bool:
	var prefs: Variant = Engine.get_meta(&"hood_rp_phone_settings") if Engine.has_meta(&"hood_rp_phone_settings") else null
	if not prefs is Object or bool((prefs as Object).call(&"shown", "contacts_" + String(r.get("id", "")))):
		return true
	match String(r.get("id", "")):
		"gang":
			var invite: Variant = _gang.get("invite")
			return invite is Dictionary and not (invite as Dictionary).is_empty()
		"kastel":
			return int(_kastel.get("unread", 0)) > 0
		"guide":
			return int(_guide.get("unread", 0)) > 0
	return false


## The Snap phone row: My phone in views/texts.gd (Snap with a confirm tap, or getting your own). {} while phones or texts
## are off, or the texts view has no open_my_phone.
func _this_phone_row() -> Dictionary:
	var texts = _texts()
	if texts == null or not texts.has_method(&"open_my_phone") or not net.feature_on(PHONES_FEATURE):
		return {}
	return {"id": "myphone", "title": hood.t("Snap phone"), "value": "", "chip": hood.t("SNAP"), "colour": CHIP_BAD,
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


# ------------------------------------------------------------------ quick search (views/phone_search.gd)

func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "contacts", _search_rows)


## The home rows for the quick search. Police and Messages are apps of their own there.
func _search_rows() -> Array:
	var out: Array = []
	for row: Dictionary in _home_entries():
		var id := String(row["id"])
		if id != "police" and id != "messages":
			out.append({"id": "contacts_" + id, "title": row["title"], "app": APP_ID,
				"words": String(SEARCH_WORDS.get(id, "")), "go": _open_entry.bind(id)})
	return out


## Opens the app, then the home row with this id.
func _open_entry(phone, id: String) -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout == null:
		return
	layout.call(&"open_app", phone, APP_ID)
	for row: Dictionary in _home_entries():
		if String(row["id"]) == id:
			(row["press"] as Callable).call()
			return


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
			if r is Dictionary and not (police and _police_line(String((r as Dictionary).get("with", "")))):
				_recent.append(r)
	_recent_reason = "" if bool((data as Dictionary).get("ok", false)) else String((data as Dictionary).get("reason", ""))
	if _mode in ["home", "recent"]:
		_refresh()


func _fill_recent(entry: Dictionary) -> void:
	if _recent_reason != "":
		_note(entry, _recent_reason)
		return
	if _recent.is_empty():
		_note(entry, hood.t("No calls or texts on this phone yet.") if _recent_asked else hood.t("Asking the server..."))
		return
	var police := police_phone()
	for row: Dictionary in _recent:
		if police and _police_line(String(row.get("with", ""))):
			continue   # a police phone has no Kastel line
		var is_call := String(row.get("kind", "")) == "call"
		var out := String(row.get("dir", "")) == "out"
		var missed := is_call and MISSED_CODES.has(String(row.get("code", "")))
		var what: String
		if missed:
			what = hood.t("No answer") if out else hood.t("Missed call")
		elif is_call:
			what = hood.t("Call out") if out else hood.t("Call in")
		else:
			what = hood.t("Text sent") if out else hood.t("Text received")
		_line(entry, String(row.get("name", "?")), _clock(int(row.get("gt", 0))), CHIP_BAD if missed else CHIP_GREY,
			_open_recent_row.bind(row), what)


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
	if _mode in ["home", "friends", "citizens", "dial"] and not _typing_screen():
		_refresh()


func _fill_friends(entry: Dictionary) -> void:
	if not net.feature_on(TEXTS_FEATURE):
		_note(entry, hood.t("Saving numbers needs text messages on this server."))
		return
	_act(entry, hood.t("Add a number"), _open_friend_add.bind(""))
	if _friends.is_empty():
		_note(entry, hood.t("Nobody saved on this phone yet."))
	var citizens := _saved_people(true)
	if not citizens.is_empty():   # J70: the city's people, a list of their own
		_line(entry, hood.t(_citizens_word()), str(citizens.size()), CHIP_GREY, _go.bind("citizens"))
	_saved_rows(entry, _saved_people(false), "friends")


## J70: citizens whose number is saved on this phone (server modules/npc_identities.gd). They answer texts, not calls.
func _fill_citizens(entry: Dictionary) -> void:
	var citizens := _saved_people(true)
	if citizens.is_empty():
		_note(entry, hood.t("Nobody saved on this phone yet."))
	_saved_rows(entry, citizens, "citizens")


## The switch `locals` calls them Locals.
func _citizens_word() -> String:
	return "Locals" if net.feature_on("locals") else "Citizens"


func _saved_people(citizens: bool) -> Array:
	return _friends.filter(func(r: Dictionary) -> bool: return bool(r.get("citizen", false)) == citizens)


func _saved_rows(entry: Dictionary, rows: Array, from: String) -> void:
	for row: Dictionary in rows:
		var number := String(row.get("number", ""))
		var out := bool(row.get("out", false))
		if bool(row.get("service", false)):   # the cashier, the bank: a name, no number
			number = hood.t("Texts only")
		_line(entry, String(row.get("name", "")), hood.t("Out of service") if out else number, CHIP_BAD if out else CHIP_GREY,
			_open_file.bind(String(row.get("number", "")), String(row.get("name", "")), true, from))


## Save a number: type it (unless `number` is given: a file's Save / Rename), then a name.
func _open_friend_add(number: String) -> void:
	_friend_number = number
	_friend_step = "name" if number != "" else "number"
	var named: bool = bool(_file.get("saved", false)) or bool(_file.get("gang", false))   # a public gang: its name is offered
	_draft = String(_file.get("name", "")).left(CONTACT_NAME_MAX) if number != "" and named else ""
	if number == "":
		_file = {}
		_file_from = "friends"
	_go("friend_add")
	_start_name_typing()


func _fill_friend_add(entry: Dictionary) -> void:
	var numbering := _friend_step == "number"
	if not numbering:
		_line(entry, hood.t("Number"), _friend_number)
	_name_box(entry)
	_note(entry, hood.t("555-0142, 5550142 or 0142. Esc stops typing.") if numbering \
		else hood.t("1 to 24 characters. Esc stops typing."))
	_act(entry, hood.t("Next: a name") if numbering else hood.t("Save on this phone"), _friend_enter)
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
	if _file.is_empty():
		_mode = "home"
		_fill_home(entry)
		return
	var phone = entry["ui"].phone
	var with := String(_file.get("with", ""))
	var saved := bool(_file.get("saved", false))
	if String(_file.get("name", with)) != with:
		_line(entry, hood.t("Number"), with)
	var citizen := _saved_people(true).any(func(r: Dictionary) -> bool: return String(r.get("number", "")) == with)
	var service := _friends.any(func(r: Dictionary) -> bool: return bool(r.get("service", false)) and String(r.get("number", "")) == with)
	_reach(entry, Callable() if citizen or service else _call_number.bind(with), func(texts) -> void: texts.open_thread(phone, with))
	if _deals() != null:
		_deals().number_rows(self, entry, with)
	if net.feature_on(TEXTS_FEATURE):
		var local := citizen or service or _recent.any(func(r: Variant) -> bool:
			return r is Dictionary and bool(r.get("local", false)) and String(r.get("with", "")) == with)
		if not local:
			_act(entry, hood.t("Rename") if saved else hood.t("Save as a friend"), _open_friend_add.bind(with))
		elif not saved:   # a local goes by their own name: the server knows it
			_act(entry, hood.t("Save as a friend"), func() -> void: net.request("text_contact", {"with": with, "name": "Local"}))
		if saved:
			_danger(entry, _confirm_label("forget", hood.t("Forget this number")), func() -> void:
				if _confirmed("forget"):
					net.request("text_contact", {"with": with, "name": ""}))


## Call and Text, side by side; each only while it works on this server (no on_call: no Call). on_text gets the texts view.
func _reach(entry: Dictionary, on_call: Callable, on_text: Callable) -> void:
	var both: Array = []
	if _calls() != null and on_call.is_valid():
		both.append({"id": "Call", "title": hood.t("Call"), "press": on_call})
	var texts = _texts()
	if texts != null and texts.has_method(&"open_thread"):
		var write := func() -> void:
			_came_from(true)
			on_text.call(texts)
		both.append({"id": "Text", "title": hood.t("Text"), "press": write})
	if not both.is_empty():
		(entry["list"] as VBoxContainer).add_child(_Row.grid(both, {"columns": 2}))


# ------------------------------------------------------------------ the gang directory (J55)

func _open_directory() -> void:
	_go("directory")
	net.request("gang_directory", {})


func _on_directory(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool((data as Dictionary).get("ok", false)) or _directory.is_empty():
		_directory = data
	elif _mode == "directory":
		_status = String((data as Dictionary).get("reason", ""))
	if _mode in ["home", "directory"]:
		_refresh()


## The public gangs as the server last sent them: [{name, number}].
func _listed_gangs() -> Array:
	var rows: Variant = _directory.get("gangs", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _fill_directory(entry: Dictionary) -> void:
	if not bool(_directory.get("ok", false)):
		var why := String(_directory.get("reason", ""))
		_note(entry, why if why != "" else String(hood.t("Asking the server...")))
		return
	var on := bool(_directory.get("on", false))
	_line(entry, hood.t("Show public gangs"), hood.t("On") if on else hood.t("Off"), CHIP_GOOD if on else CHIP_GREY,
		_switch_directory.bind(not on))
	if not on:
		return
	var rows := _listed_gangs()
	if rows.is_empty():
		_note(entry, hood.t("No gang is public right now."))
	for row: Dictionary in rows:
		_line(entry, String(row.get("name", "")), String(row.get("number", "")), CHIP_GREY, _open_listed.bind(row))


func _switch_directory(on: bool) -> void:
	_status = ""
	if not net.request("gang_directory", {"on": on}):
		_status = hood.t("Not connected to an RP server.")
		_refresh(true)


## A public gang's file: the same as any number's, under the gang's name until you save your own.
func _open_listed(row: Dictionary) -> void:
	var number := String(row.get("number", ""))
	for friend: Dictionary in _friends:
		if String(friend.get("number", "")) == number:
			_open_file(number, String(friend.get("name", "")), true, "directory")
			return
	_open_file(number, String(row.get("name", number)), false, "directory")
	_file["gang"] = true


# ------------------------------------------------------------------ KASTEL Network

## A line with no row on a police phone.
func _police_line(line: String) -> bool:
	return line == KASTEL_LINE or (line == FIRMWARE_LINE and _hidden_for_police("firmware"))


func _open_kastel() -> void:
	if police_phone():
		return   # a police phone has no Kastel thread
	_go("kastel")
	_ask_kastel()


## which: "guide" or "desk".
func _open_helper(which: String) -> void:
	if police_phone() and _hidden_for_police(which):
		return
	_go(which)
	_ask_kastel()


## The thread on screen: KASTEL's, or the Guide's or the Desk Sergeant's on their own.
func _thread() -> Dictionary:
	if _mode == "desk":
		return _desk
	return _guide if _mode == "guide" else _kastel


func _ask_kastel() -> void:
	net.request({"guide": "quest_guide", "desk": "quest_desk"}.get(_mode, "kastel_thread"), {})
	if _mode == "kastel" and net.feature_on(QUESTS_FEATURE):
		net.request("quest_rows", {})


func _on_helper(data: Variant, which: String) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var has_thread := d.get("msgs") is Array
	if which == "desk" and (has_thread or _desk.is_empty()):
		_desk = d
	elif which == "guide" and (has_thread or _guide.is_empty()):
		_guide = d
	if _mode == which:
		_status = "" if has_thread else String(d.get("reason", ""))
	if _mode in ["home", which]:
		_refresh()


func _on_quest_rows(data: Variant) -> void:
	if not data is Dictionary or data == _quest_rows:
		return
	_quest_rows = data
	if _mode in ["home", "kastel"]:
		_refresh()


## KASTEL Network is called back (server modules/kastel_guide.gd called): it picks up and says what is open now.
func _call_kastel() -> void:
	var calls = _calls()
	if calls != null:
		calls.call(&"dial", KASTEL_LINE)


func _on_kastel(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if d.get("msgs") is Array:
		_kastel = d
		if not _mode in ["guide", "desk"]:
			_status = ""
	else:   # a refused reply: keep the thread on screen, say why
		if not _mode in ["guide", "desk"]:
			_status = String(d.get("reason", ""))
		if _kastel.is_empty():
			_kastel = d
	if _mode in ["home", "kastel"]:
		_refresh()


## A new network text: ask for the thread again while its screen is up (marks it read, brings the options).
func _on_text_new(data: Variant) -> void:
	if not data is Dictionary:
		return
	var with := String((data as Dictionary).get("with", ""))
	if not with in [KASTEL_LINE, GUIDE_LINE, DESK_LINE]:
		if _mode == "home":
			_refresh.call_deferred()   # Messages' count, once views/texts.gd has it
		return
	var which := String({GUIDE_LINE: "guide", DESK_LINE: "desk"}.get(with, "kastel"))
	if _mode == which and _page_visible():
		_ask_kastel()
		return
	var thread: Dictionary = _kastel
	if which != "kastel":
		thread = _desk if which == "desk" else _guide
	thread["unread"] = int(thread.get("unread", 0)) + 1
	if _mode == "home":
		_refresh()


func _fill_kastel(entry: Dictionary) -> void:
	if not net.feature_on(KASTEL_FEATURE):
		_note(entry, hood.t("The Kastel network is quiet on this server."))
		return
	var thread := _thread()
	if not thread.get("msgs") is Array:
		var why := String(thread.get("reason", ""))
		_note(entry, why if why != "" else String(hood.t("One moment...") if _mode == "desk" else hood.t("Asking the network...")))
		return
	var menu := _kastel_menu_rows()
	if not menu.is_empty():
		_fill_kastel_menu(entry, menu)
		return
	var list: VBoxContainer = entry["list"]
	var msgs: Array = thread["msgs"]
	if msgs.is_empty():
		var none := String(thread.get("reason", ""))
		_note(entry, none if none != "" else String(hood.t("Nothing yet.") if _mode == "desk" else hood.t("Nothing from the network yet.")))
	for msg: Variant in msgs:
		if msg is Dictionary:
			list.add_child(bubble(_Row, with_keys(String((msg as Dictionary).get("body", ""))),
				bool((msg as Dictionary).get("mine", false)), _clock(int((msg as Dictionary).get("gt", 0)))))
	var options: Array = _kastel_list("options")
	for o: Variant in options:
		if o is Dictionary:
			_act(entry, String((o as Dictionary).get("label", "")), _kastel_reply.bind(String((o as Dictionary).get("id", ""))))
	var goal: Dictionary = thread.get("goal", {}) if thread.get("goal") is Dictionary else {}
	if not goal.is_empty():   # the server ticks it off by itself: nothing to press
		var now_text: String = hood.t("Now: %s (%d of %d)") % [hood.t(String(goal.get("label", ""))),
			int(goal.get("n", 0)), int(goal.get("of", 0))]
		if int(goal.get("pay", 0)) > 0:
			now_text += hood.t(", pays $%d") % int(goal["pay"])
		_note(entry, now_text).name = "KastelGoal"
	for path: Variant in _kastel_list("goals"):   # the open stage of the path, ticked off the same way
		if path is Dictionary:
			var stage: Dictionary = path
			var stage_text: String = "%s: %s (%d of %d)" % [hood.t(String(stage.get("title", ""))),
				hood.t(String(stage.get("label", ""))), int(stage.get("n", 0)), int(stage.get("of", 0))]
			if int(stage.get("pay", 0)) > 0:
				stage_text += hood.t(", pays $%d") % int(stage["pay"])
			_note(entry, stage_text).name = "QuestGoal_" + String(stage.get("path", ""))
	if String(thread.get("first", "")) != "":   # the other paths wait
		_note(entry, hood.t(String(thread["first"]))).name = "QuestFirst"
	if _mode == "kastel" and bool(_quest_rows.get("call", false)) and not police_phone() and _calls() != null:
		_act(entry, hood.t("Call"), _call_kastel, CHIP_RANGE).name = "KastelCall"
	for row: Array in [["topics", "KastelAsk", hood.t("Ask a question"), "ask"], ["settings", "KastelSettings", _settings_title(), "set"]]:
		if not _kastel_list(String(row[0])).is_empty():
			_act(entry, String(row[2]), _kastel_open_menu.bind(String(row[3]))).name = String(row[1])
	if not bool(thread.get("owner", true)) and options.is_empty() and not msgs.is_empty():
		_note(entry, hood.t("Not your phone: he won't talk to you.") if _mode in ["guide", "desk"] else hood.t("Not your phone: the network won't talk to you."))
	_scroll_to_end(entry)


func _kastel_list(key: String) -> Array:
	var rows: Variant = _thread().get(key)
	return rows if rows is Array else []


## The menu with the calls setting: during the tour it has the tour's too.
func _settings_title() -> String:
	return hood.t("Calls") if bool(_thread().get("done", false)) else hood.t("Calls and the tour")


func _kastel_open_menu(menu: String) -> void:
	_kastel_menu = menu
	_status = ""
	_refresh(true)


## What the menu now open offers: [{id, label}]. "ask": the question groups; "ask:<group>": its questions; "set":
## calls and the tour. Empty: the thread shows instead.
func _kastel_menu_rows() -> Array:
	match _kastel_menu:
		"":
			return []
		"ask":
			return _kastel_list("topics")
		"set":
			return _kastel_list("settings")
	for group: Variant in _kastel_list("topics"):
		if group is Dictionary and _kastel_menu == "ask:" + String((group as Dictionary).get("id", "")):
			return (group as Dictionary).get("asks", [])
	return []


func _fill_kastel_menu(entry: Dictionary, rows: Array) -> void:
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var id := String((row as Dictionary).get("id", ""))
		var press: Callable = _kastel_open_menu.bind("ask:" + id) if _kastel_menu == "ask" else _kastel_reply.bind(id)
		_act(entry, hood.t(String((row as Dictionary).get("label", ""))), press)


## The network's words with the player's own keys in place of the tokens {key:<binds.gd id>} and {game:<game action>}
## (server modules/kastel_guide.gd). Also used by views/calls.gd.
func with_keys(text: String) -> String:
	if not text.contains("{"):
		return text
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	var out := text
	for found: RegExMatch in _token.search_all(text):
		var id := found.get_string(2)
		var key := ""
		if binds != null and is_instance_valid(binds):
			key = String(binds.call(&"key_text", id)) if found.get_string(1) == "key" \
				else String(binds.call(&"guide_key", {"game": id}))
		out = out.replace(found.get_string(0), key if key != "" and key != "?" else hood.t("its key"))
	return out


func _kastel_reply(id: String) -> void:
	_kastel_menu = ""
	_status = hood.t("Sending...")
	if not net.request({"guide": "quest_guide_reply", "desk": "quest_desk_reply"}.get(_mode, "kastel_reply"), {"option": id}):
		_status = hood.t("Not connected to an RP server.")
	_refresh(true)


## One message, here and in Texts (views/texts.gd): the phone's own on the right in the light fill, the other side's on
## the left outlined. kit: views/phone_row.gd.
static func bubble(kit: GDScript, text: String, mine: bool, when_text: String) -> Control:
	var box := PanelContainer.new()
	box.name = "Bubble"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = kit.frame_box(BUBBLE_MINE if mine else BUBBLE_THEIRS, PhoneWindow.OUTLINE, 0 if mine else 1)
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	box.add_theme_stylebox_override("panel", sb)
	box.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	box.add_child(col)
	var body: Label = kit.label(text, kit.TEXT, Color.BLACK if mine else PhoneWindow.FG)
	body.name = "Body"
	# as wide as its longest line, up to BUBBLE_W; a long text wraps there and is never cut
	body.custom_minimum_size = Vector2(minf(kit.text_width(text, kit.TEXT) + 2.0, BUBBLE_W), 0)
	col.add_child(body)
	var when: Label = kit.number_label(when_text, kit.META, Color(0.25, 0.25, 0.22) if mine else PhoneWindow.DIM)
	when.name = "When"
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
	_note(entry, hood.t("They count every phone on their lines. Call to hear how busy the city is."))
	if not _firmware.is_empty():
		(entry["list"] as VBoxContainer).add_child(_Row.para(String(_firmware.get("text", ""))))
	if _calls() != null:
		_act(entry, hood.t("Call"), _call_firmware)
	else:
		_note(entry, hood.t("Phone calls are off on this server."))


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
	var list: VBoxContainer = entry["list"]
	_name_box(entry)
	var keys: Array = []
	for key: String in DIAL_KEYS:
		keys.append({"id": "Key" + key, "title": key, "press": _dial_key.bind(key)})
	list.add_child(_Row.grid(keys, {"columns": 3}))
	_act(entry, hood.t("Call"), func() -> void: _call_number(_draft))
	for c: Dictionary in _friends:
		if not bool(c.get("out", false)) and not bool(c.get("service", false)):
			_line(entry, String(c.get("name", "")), String(c.get("number", "")), CHIP_GREY,
				_call_number.bind(String(c.get("number", ""))))
	_show_name()


## One dial key: a digit or "-" goes on the end of the number, "<" takes one off.
func _dial_key(key: String) -> void:
	if key == "<":
		_draft = _draft.left(-1)
	elif _draft.length() < TO_MAX:
		_draft += key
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
	return hm if day == today else _cdate().stamp(day, hm, "D%d %s" % [day, hm])


# ------------------------------------------------------------------ gang

func _fill_gang(entry: Dictionary) -> void:
	if _gang.is_empty():
		_note(entry, hood.t("Asking the server..."))
		return
	if bool(_gang.get("police", false)):
		_note(entry, hood.t("Police officers can't be in a gang."))
		return
	var invite: Dictionary = _gang.get("invite", {})
	if not invite.is_empty():
		_line(entry, hood.t("%s invites you to join") % String(invite.get("from", "")), String(invite.get("name", "")), CHIP_RANGE)
		_act(entry, hood.t("Join %s") % String(invite.get("name", "")), _open_nick.bind("accept",
			String(invite.get("gang", ""))))
		_act(entry, hood.t("Say no"), _ask.bind({"op": "decline"}))
	var gang: Dictionary = _gang.get("gang", {})
	var seized := bool(_gang.get("seized", false))   # someone else's phone (docs/phones.md): read only
	if gang.is_empty():
		if invite.is_empty():
			_note(entry, hood.t("You're not in a gang."))
		_marked_lines(entry, 0)
		if not seized:
			_act(entry, hood.t("Start a gang ($%d)") % int(_gang.get("price", 0)), _open_create)
		_gang_soon(entry)
		return
	var size := int(gang.get("size", 0))
	var cap := int(gang.get("max", 0))
	var many: String = hood.t("%d of %d") % [size, cap] if cap > 0 else str(size)
	_line(entry, hood.t("Members"), hood.t("%s, %d online") % [many, _online_members()], CHIP_WHITE, _go.bind("gang_members"))
	_line(entry, hood.t("Ranks"), str(_rank_rows().size() + 1), CHIP_WHITE, _go.bind("gang_ranks"))
	if _deals() != null:
		_deals().gang_rows(self, entry)
	if _fronts() != null:
		_fronts().gang_rows(self, entry)
	if _turf() != null:
		_turf().gang_rows(self, entry)
	if _hired() != null:
		_hired().gang_rows(self, entry)
	_line(entry, hood.t("You go by"), String(_gang.get("nick", "")), CHIP_WHITE,
		Callable() if seized else _open_nick.bind("own", ""))
	if bool(_gang.get("nick_auto", false)):
		_note(entry, hood.t("Pick your own nickname: the gang only sees that."))
	_line(entry, hood.t("Your rank"), String(_gang.get("rank_name", "")))
	_marked_lines(entry, int(gang.get("traitor_left", 0)))
	if gang.has("public"):
		var listed := bool(gang["public"])
		_line(entry, hood.t("Gang directory"), hood.t("Public") if listed else hood.t("Private"),
			CHIP_GOOD if listed else CHIP_GREY, _switch_public if _can("directory") else Callable())
	var texts = _texts()
	if texts != null and texts.has_method(&"open_gang"):
		var id := String(gang.get("id", ""))
		var phone = entry["ui"].phone
		_act(entry, hood.t("Gang chat"), func() -> void:
			_came_from(true)
			texts.open_gang(phone, id))
	if _can("invite"):
		_act(entry, hood.t("Invite someone"), _open_players)
	if _can("radio"):
		_act(entry, hood.t("New radio frequency"), ask_sure.bind(hood.t("New radio frequency"),
			[hood.t("Lost and stolen radios are cut off.")], _ask.bind({"op": "radio_freq"})))
	if seized:
		_note(entry, hood.t("Not your phone: read only."))
	elif int(_gang.get("level", -1)) == 0:
		_danger(entry, hood.t("Disband the gang"), ask_sure.bind(hood.t("Disband the gang"),
			[hood.t("The gang is gone for good, for everyone in it.")], _ask.bind({"op": "disband"})))
	else:
		_danger(entry, hood.t("Leave the gang"), ask_sure.bind(hood.t("Leave the gang"),
			[hood.t("You can only come back with a new invite.")], _ask.bind({"op": "leave"})))
	_gang_soon(entry)


## Who in the gang is marked traitorous and for how long: the gang, and you when your own mark is the longer one (you were
## in a gang when it was marked; it stays with you when you leave).
func _marked_lines(entry: Dictionary, gang_left: int) -> void:
	var own := int(_gang.get("marked_left", 0))
	if gang_left > 0:
		_line(entry, hood.t("Gang marked traitorous"), _left_text(gang_left), CHIP_BAD)
	if own > gang_left:
		_line(entry, hood.t("You are marked traitorous"), _left_text(own), CHIP_BAD)


func _left_text(seconds: int) -> String:
	var hours := ceili(seconds / 3600.0)
	return hood.t("%d h left") % hours if hours < 24 else hood.t("%d d %d h left") % [hours / 24, hours % 24]


## The boss: private at once, public after the question (everyone gets the number). Front cards are the quiet way.
func _switch_public() -> void:
	if bool((_gang.get("gang", {}) as Dictionary).get("public", false)):
		_ask({"op": "public", "on": false})
	else:
		var lines := [hood.t("Others see your gang's name and your number, so they can reach you."),
			hood.t("Police don't see it. You can leave any time.")]
		var quiet: Dictionary = _fronts().offer() if _fronts() != null else {}
		ask_sure(hood.t("Gang directory"), lines, _ask.bind({"op": "public", "on": true}), quiet)


## ARE YOU SURE? on a screen of its own (phone_row.gd question). YES goes back to the screen it was asked on, then does
## `yes`; NO and Back only go back. offer: {text, press}. Also for the views that draw on this page (gang_deals.gd,
## gang_heists.gd, front_cards.gd).
func ask_sure(title: String, lines: Array, yes: Callable, offer := {}) -> void:
	_question = {"title": title, "lines": lines, "yes": yes, "offer": offer, "from": _mode}
	_go("sure")


func _fill_sure(entry: Dictionary) -> void:
	_Row.question(entry["list"], {"ask": hood.t("ARE YOU SURE?"), "yes": hood.t("YES"), "no": hood.t("NO")},
		_question["lines"], _answer.bind(true), _answer.bind(false), _question["offer"])


func _answer(yes: bool) -> void:
	var asked := _question
	if asked.is_empty():
		return
	_go(String(asked["from"]))
	if yes:
		(asked["yes"] as Callable).call()


func _fill_members(entry: Dictionary) -> void:
	for row: Dictionary in _gang.get("members", []):
		var me := bool(row.get("me", false))
		var online := bool(row.get("online", false))
		var name := String(row.get("name", ""))
		_line(entry, hood.t("%s (you)") % name if me else name, hood.t("Online") if online else hood.t("Offline"),
			CHIP_GOOD if online else CHIP_GREY, Callable() if me else _open_member.bind(String(row.get("key", ""))),
			String(row.get("rank_name", "")))


## Coming soon on the gang screen (J3, 2026-12-14): Territory left the phone's grid for the Vehicles app and waits
## here, next to the biggest gang, which waits on it (roadmap.gd "Territory"). Plain lines, no buttons. With the switch
## `territory` on both are built: rows of views/territory.gd, for members only, and nothing waits here.
const GANG_SOON := ["Territory", "The biggest gang"]


func _gang_soon(entry: Dictionary) -> void:
	if net.feature_on("territory"):
		return
	(entry["list"] as VBoxContainer).add_child(_Row.head(hood.t("Coming soon")))
	for what: String in GANG_SOON:
		_line(entry, hood.t(what))


func _fill_member(entry: Dictionary) -> void:
	var row := _member_row(_member)
	if row.is_empty():
		_mode = "gang_members"
		_fill_members(entry)
		return
	var level := int(row.get("level", -1))
	var online := bool(row.get("online", false))
	_line(entry, hood.t("Rank"), String(row.get("rank_name", "")))
	_line(entry, hood.t("Status"), hood.t("Online") if online else hood.t("Offline"), CHIP_GOOD if online else CHIP_GREY)
	# no Text button: that needs their real name, and the gang file never shows it. Call goes by key: the server
	# finds their phone and never sends the number.
	var key := _member
	if _calls() != null and not bool(row.get("me", false)):
		_act(entry, hood.t("Call"), _call_gang.bind(key))
	if bool(row.get("nick", false)):
		_act(entry, hood.t("Change their nickname"), _open_nick.bind(key, ""))
	if bool(row.get("promote", false)):
		_act(entry, hood.t("Promote to %s") % _level_name(level - 1), _ask.bind({"op": "promote", "key": key}))
	if bool(row.get("demote", false)):
		_act(entry, hood.t("Demote to %s") % _level_name(level + 1), _ask.bind({"op": "demote", "key": key}))
	if int(_gang.get("level", -1)) == 0:
		_act(entry, hood.t("Make %s") % _level_name(0), ask_sure.bind(hood.t("Make %s") % _level_name(0),
			[hood.t("%s leads the gang from now on. Only they can give it back.") % String(row.get("name", ""))],
			_ask.bind({"op": "leader", "key": key})))
	if bool(row.get("kick", false)):
		_danger(entry, hood.t("Remove from the gang"), ask_sure.bind(hood.t("Remove from the gang"),
			[hood.t("%s is out of the gang at once.") % String(row.get("name", ""))], _ask.bind({"op": "kick", "key": key})))


## The name box, styled like the game's chat box (ui/hud_chat.gd `_field`): flat, the phone's font and colours. A
## LineEdit only for its look: not editable and never focused; _show_name writes the name into it (with a "_" caret
## while typing), and a tap on it starts typing.
func _name_box(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var field := LineEdit.new()
	field.name = "NameBox"
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(0, _Row.BUTTON_H)
	field.add_theme_font_override("font", _Row.font())
	field.add_theme_font_size_override("font_size", _Row.TEXT)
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
	list.add_child(field)


func _fill_create(entry: Dictionary) -> void:
	_name_box(entry)
	_note(entry, hood.t("3 to 24 characters. Esc stops typing."))
	_line(entry, hood.t("Costs"), "$%d" % int(_gang.get("price", 0)))
	_line(entry, hood.t("Your cash"), "$%d" % GameState.cash_count())
	_act(entry, hood.t("Next: your nickname"), _create)
	_note(entry, hood.t("The money is gone for good. You lead the gang as its Boss."))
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
	if _nick_for != "create" and _nick_for != "accept" and _nick_for != "own":
		_line(entry, hood.t("Member"), String(_member_row(_nick_for).get("name", "")))
	_name_box(entry)
	_note(entry, hood.t("2 to 20 characters. Esc stops typing."))
	var label: String = hood.t("Save the nickname")
	if _nick_for == "create":
		var price := int(_gang.get("price", 0))
		_line(entry, hood.t("Gang"), _gang_draft)
		_line(entry, hood.t("Costs"), "$%d" % price)
		label = hood.t("Start it ($%d)") % price
	elif _nick_for == "accept":
		_line(entry, hood.t("Gang"), String((_gang.get("invite", {}) as Dictionary).get("name", "")))
		label = hood.t("Join")
	_act(entry, label, _send_nick)
	_note(entry, hood.t("The gang knows you only by this, never by your name."))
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
	_line(entry, _level_name(0), "1", CHIP_WHITE, _open_rank.bind(LEADER_RANK), hood.t("Every right"))
	for rank: Dictionary in _rank_rows():
		_line(entry, String(rank.get("name", "")), str(int(rank.get("size", 0))), CHIP_WHITE,
			_open_rank.bind(String(rank.get("id", ""))), _rights_text(rank))
	if _can("ranks") and _rank_rows().size() < int(_gang.get("ranks_max", 5)):
		_act(entry, hood.t("Add a rank"), _open_rank_name.bind(""))
	_note(entry, hood.t("New members get the lowest rank."))


## One rank's file: its place, members and rights; for the leader, the switches, rename, move and delete.
func _fill_rank(entry: Dictionary) -> void:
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
	_line(entry, hood.t("Level"), hood.t("%d of %d") % [level, count])
	var edits := _can("ranks")
	for perm: String in ["invite", "kick", "promote", "machines", "stash"] + (["crew"] if net.feature_on("gang_people") else []):
		var on := bool(rank.get(perm, false))
		_line(entry, _perm_title(perm), hood.t("On") if on else hood.t("Off"), CHIP_GOOD if on else CHIP_GREY,
			_ask.bind({"op": "rank_perm", "rank": id, "perm": perm, "on": not on}) if edits else Callable())
	if edits:
		_act(entry, hood.t("Rename"), _open_rank_name.bind(id))
		if level > 1:
			_act(entry, hood.t("Move up"), _ask.bind({"op": "rank_move", "rank": id, "dir": -1}))
		if level < count:
			_act(entry, hood.t("Move down"), _ask.bind({"op": "rank_move", "rank": id, "dir": 1}))
		if count > 1:
			_danger(entry, hood.t("Delete the rank"), ask_sure.bind(hood.t("Delete the rank"),
				[hood.t("Its members move one rank down (up, if it is the lowest).")], _ask.bind({"op": "rank_delete", "rank": id})))
	_people_lines(entry, rank.get("people", []))


## The leader's title as a rank file: who holds it (by nickname); the leader renames it.
func _fill_leader_rank(entry: Dictionary) -> void:
	var top: Variant = _gang.get("leader", {})
	_line(entry, hood.t("Level"), hood.t("The top"))
	_line(entry, hood.t("Rights"), hood.t("Every right"))
	if _can("ranks"):
		_act(entry, hood.t("Rename"), _open_rank_name.bind(LEADER_RANK))
	var acting: Variant = _gang.get("acting", {})
	if acting is Dictionary and bool((acting as Dictionary).get("take", false)):   # the boss is gone for a month
		_act(entry, hood.t("Take the lead"), ask_sure.bind(hood.t("Take the lead"),
			[hood.t("You lead the gang from now on.")], _ask.bind({"op": "take_lead"})))
	_people_lines(entry, (top as Dictionary).get("people", []) if top is Dictionary else [])


## Who holds a rank, one line each, by gang nickname (all the server sends).
func _people_lines(entry: Dictionary, people: Variant) -> void:
	(entry["list"] as VBoxContainer).add_child(_Row.head(hood.t("Held by")))
	if not people is Array or (people as Array).is_empty():
		_note(entry, hood.t("Nobody"))
		return
	for nick: Variant in people:
		_line(entry, String(nick))


## The rank name screen: a new rank (_naming "") or a new name for one.
func _fill_rank_name(entry: Dictionary) -> void:
	_name_box(entry)
	_note(entry, hood.t("2 to 16 characters. Esc stops typing."))
	_act(entry, hood.t("Add the rank") if _naming == "" else hood.t("Save the name"), _send_rank_name)
	if _naming == "":
		_note(entry, hood.t("It goes at the bottom: new members get it."))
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
	if bool(rank.get("machines", false)):
		parts.append(hood.t("computers"))
	if bool(rank.get("stash", false)):
		parts.append(hood.t("stash"))
	if bool(rank.get("crew", false)) and net.feature_on("gang_people"):
		parts.append(hood.t("hire"))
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
		"machines":
			return hood.t("Looks after the computers")
		"stash":
			return hood.t("Can take from the stash")
		"crew":
			return hood.t("Can hire and post people")
		_:
			return hood.t("Can promote lower ranks")


func _typing_screen() -> bool:
	return _mode in ["gang_create", "rank_name", "nick", "dial", "friend_add", "front_name"]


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
			elif _mode == "front_name" and _fronts() != null:
				_fronts().send_name(_draft)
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
	box.border_color = PhoneWindow.FG if typing else PhoneWindow.OUTLINE
	box.set_border_width_all(int(_Row.BORDER))
	box.content_margin_left = 8
	box.content_margin_right = 8
	for entry: Dictionary in _pages:
		var found: Variant = entry.get("name_field")
		if found == null or not is_instance_valid(found):
			continue
		var field: LineEdit = found
		field.text = _draft + ("_" if typing else "")
		field.caret_column = field.text.length()   # a long text shows its end
		field.placeholder_text = _placeholder() if typing else String(hood.t("Tap to type"))
		for state: String in ["normal", "read_only", "focus"]:
			field.add_theme_stylebox_override(state, box)


func _placeholder() -> String:
	match _mode:
		"dial":
			return hood.t("A number or a name")
		"friend_add":
			return "555-0142" if _friend_step == "number" else String(hood.t("Their name"))
		"rank_name":
			return hood.t("Rank name")
		"nick":
			return hood.t("Gang nickname")
		"front_name":
			return hood.t("Front name")
	return hood.t("Gang name")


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
	if _people.is_empty():
		_note(entry, hood.t("Nobody else is in town."))
		return
	var mine := _my_gang_id()
	for row: Dictionary in _people:
		var open := _open_player.bind(int(row.get("peer", 0)))
		if not bool(row.get("known", false)):
			_line(entry, "???", hood.t("Stranger"), CHIP_GREY, open)
			continue
		var gang_id := String(row.get("gang", ""))
		var value: String = hood.t("Met")   # another gang is never named here: the server doesn't send it
		var colour := CHIP_GREY
		if gang_id != "" and gang_id == mine:
			value = hood.t("Your gang")
			colour = CHIP_GOOD
		elif gang_id != "":
			value = _gang_name(gang_id)
			colour = CHIP_RANGE
		_line(entry, String(row.get("name", "")), value, colour, open)


func _fill_player(entry: Dictionary) -> void:
	var row := _person(_peer)
	if row.is_empty():
		_status = hood.t("They left town.")
		_mode = "players"
		_fill_players(entry)
		return
	var gang_id := String(row.get("gang", ""))
	if bool(row.get("known", false)):
		var name := String(row.get("name", ""))
		var phone = entry["ui"].phone
		if gang_id != "":
			_line(entry, hood.t("Gang"), _gang_name(gang_id))
		# the server resolves the name like a text (people you know)
		_reach(entry, func() -> void: _call_number(name), func(texts) -> void: texts.open_thread(phone, name))
	else:
		_note(entry, hood.t("Shake hands to learn their name."))
	if _can("invite") and gang_id == "" and not (_gang.get("gang", {}) as Dictionary).is_empty():
		_act(entry, hood.t("Invite to %s") % String((_gang.get("gang", {}) as Dictionary).get("name", "")),
			_ask.bind({"op": "invite", "peer": _peer}))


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


## An action that takes two taps on its own button (forgetting a number). Gang actions ask on a screen: ask_sure.
func _confirmed(action: String, text := "") -> bool:
	if _confirm == action:
		_confirm = ""
		return true
	_confirm = action
	_status = text if text != "" else String(hood.t("Tap again to confirm."))
	_refresh(true)
	return false


func _confirm_label(action: String, text: String) -> String:
	return hood.t("Tap again: %s") % text if _confirm == action else text


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
