extends Node
## The Z radial: one ring for every HOOD RP menu, and the RP actions on another player (docs/interact_menu.md). MIT,
## by Rekington. Design: docs/research/menus_voice_hud_and_kastel_quest.md sections 2 and 3; H2 (2026-12-11): "Z as a
## radial menu, so the function menus are sections of it and you never move your hand off the mouse".
##
## - Z (hold): the Quick menu ring opens in the middle of the screen (a game window: the mouse is freed and the camera
##   holds still). You keep walking or driving (F1.3): it lets the movement keys through like the game's phone
##   (JuicyWindow.allows_movement); every other key stays with the ring. While you move the ring keeps up (_follow): the
##   INTERACT ring closes when its player is out of reach, the first ring greys or wakes INTERACT. The ring floats on its own (J18): no backdrop, no panel, no title and no BACK button. Move the
##   mouse toward a slice (it shows pressed) and click: it runs. Letting go of Z closes the ring (and any ring under
##   it) without running anything; Z again or Esc closes it too.
##   Each slice shows its own key in the game's key cap (white text), so every key still works on its own.
##   The ring (SLICES, add_slice; clockwise from the top):
##     INTERACT      the RP actions on the player you look at (what Z did before; greyed with nobody in front, unless
##                   an on_no_target hook can use it, e.g. a dead body to bag): opens the actions ring
##     PHONE (M)     the game's phone key (UIManager.toggle_phone, gated by parts/phone_item.gd)
##     RADIO (F2)    the radio window (views/radio.gd, feature voice_radio)
##     HOOD RP MENU (F5)   views/main_menu.gd on its last tab
##     ID CARD (F7)  your own card (views/id_card.gd)
##     KIT           kit up or put your gear away (views/kit.gd; its only home since J81, no key of its own)
##     POLICE APP    police only (a police phone): the phone on the Police app
##     MORE          the second ring: MY CHARACTER (the menu's ME page), REPORT (F8), ADMIN (F9, staff only)
##   At most MAX_SLICES slices on a ring: past that, the last slice is MORE and opens the rest (a drilldown). A right
##   click on a second ring (MORE, INTERACT) goes up one ring; there is no BACK button.
##   Actions ("player" entries, the INTERACT ring): INTRODUCE YOURSELF (intro_offer {to}, feature `intros`), SHOW ID
##   CARD (card_show {to}), SHOW LICENCES (licence_show {to}, feature `careers`), GIVE YOUR NUMBER (number_give {to},
##   feature `messages`), GIVE CASE ACCESS, GIVE YOUR CASE and (police only) DEMAND CASE UNLOCK (views/cases.gd, feature
##   `cargo_cases`; HIRE TO MOVE went with J22), CHIP AND PIN (views/card_reader.gd: hold your card reader out), SEARCH and ROB (views/robbery.gd, feature `robbery`; greyed out as coming soon while that
##   feature is off, except SEARCH while `downed` is on: on someone who is down the server makes it a loot,
##   docs/downed.md), CUFF / UNCUFF (views/cuffs.gd), GRAB and the
##   kidnap rows (views/kidnap.gd), GIVE ITEM greyed out as coming soon.
##   A slice runs when the mouse button comes up, and nothing closes the ring while one is down: once the ring is gone the
##   game reads a held button as firing or aiming.
## - Cuffed, surrendered, downed or held by a kidnapper (TIED, J98): the ring doesn't open, an open one closes, and the
##   server refuses what it would ask.
## - Police: on a police phone (views/phone_layout.gd police_phone(), anyone in the force) no illegal option shows on
##   any ring: ILLEGAL ids and every entry or slice with `illegal: true` are left out (ROB, GRAB, HUMAN SHIELD, PUT IN
##   CAR). Slices with `police: "only"` show only on a police phone, `police: "never"` only off one.
## - F5 had a "You" window of "self" entries until 2026-12-10. Every row in it had a home of its own already, so it
##   was folded into the HOOD RP menu, whose first page is ME; the menu itself is on F5 since J81 (views/main_menu.gd).
##   add() refuses every "self" entry, and the old ids in MOVED_OUT, so an older caller (views/hands_up.gd,
##   views/radio.gd) can't make a second home again. The Quick menu slices only open those homes.
## The key is the InputMap action hood_rp_quick (Z) from parts/binds.gd, rebindable.
## The client only names the target; the server checks the distance, the target and everything else for every
## action (hood_rp_server modules/intros.gd, characters.gd, interact.gd, cases.gd, courier_hire.gd, robbery.gd,
## cuffs.gd) and answers with its own toasts.
##
## A number given to you (number_given {from, face, number}) opens the small "Phone number" window: SAVE CONTACT
## sends the texts module's own text_contact {with: number, name}; its answer (text_result) is shown by
## views/texts.gd.
##
## Hooks for other systems: Engine.get_meta(&"hood_rp_interact") is this node.
##   add(id, entry)      add an action on another player or replace one with the same id (the placeholders "search",
##                       "rob" are replaced this way by views/robbery.gd, which loads before this file and so calls
##                       add() deferred; "give_item" is still a placeholder). entry:
##                         label: String      button text, CAPITALS like the game's buttons
##                         who: "player"      the INTERACT ring ("self" is refused: ME is a page of the F5 menu)
##                         run: Callable      run(peer: int): the target's peer id; the radial closes first. Ask
##                                            the server; never decide on the client.
##                         order: int         position (lower first; clockwise from the top); kept from the
##                                            replaced entry if left out
##                         feature: String    only while this server feature is on ("" = always)
##                         soon: bool         shown greyed out with "coming soon", not pressable
##                         illegal: bool      never shown on a police phone (ILLEGAL lists the ids known so far)
##                         police_only: bool  only on a police phone (DEMAND CASE UNLOCK; the server checks duty)
##                         show: Callable     show() -> bool: left out while false (SHOW BUSINESS CARD: none carried)
##   remove(id)
##   add_slice(id, entry)   a slice on the Quick menu ring (kitted mode, H1, adds "kit" this way). entry:
##                         label: String      CAPITALS
##                         key: String        the key shown in its key cap: a parts/binds.gd id ("radio_menu") or a
##                                            game action ("toggle_phone"); "" = no key cap
##                         run: Callable      run(): the radial closes first (unless `stays`)
##                         order: int         clockwise from the top (lower first)
##                         group: "main" | "more"   "more": always on the MORE ring
##                         feature, illegal   as for add()
##                         police: "" | "only" | "never"
##                         show: Callable     show() -> bool: left out while false (staff only, ...)
##                         ready: Callable    ready() -> bool: greyed out while false
##                         sub: Callable      sub() -> String: a second, small line (INTERACT: who you look at)
##                         stays: bool        the radial stays open for run() (it opens a ring of its own)
##   remove_slice(id)
##   on_no_target(id, fn, can)  fn() -> bool, asked in order of id when INTERACT finds no player in front; true = it
##                           handled the key (views/body_bags.gd: a dead body). can() -> bool says whether fn would
##                           take it now, so INTERACT is not greyed. An invalid fn removes it.
##   target_peer() -> int    the player the actions would aim at right now (0 = nobody)
##   entries(who) -> Array   the actions shown now for "player", in order ("self": always empty)
##   ring_ids(page, depth)   the slice ids a ring shows now ("top" or "player"; depth 1 = its MORE ring), "more" for
##                           the MORE slice. Needs no window (the self-test reads it per role).
##   open_page(page)         open the radial on "top", "more" or "player" (the self-test)
##   shown_ids() -> Array    the slice ids drawn now
##
## The radial is drawn with the game's own pieces only: a game window (hood.ui.window, which also frees the mouse
## and blocks gameplay keys like every game window), the game's item rows (UITheme.apply_item_button on JuicyButton,
## with its hover and click sounds) placed on a ring, the game's key caps (InputHints.make_keycap, white text) and
## the game's fonts. The slice the mouse points at is shown pressed (the item row's own pressed look). No custom art.
##
## Why Z: the game binds F1 (camera), F3 (debug), F4 (HUD) and letters (GameConfig.DEFAULT_KEYS,
## autoload/game_config.gd); Z is not one of them (parts/binds.gd checks every key against the game's binds and shows
## a clash in red). Z also checks that nobody is typing on the phone (parts/phone_keys.gd).
##
## Game pieces used: UIManager.find_window / gameplay_has_focus / is_chat_composing / local_player / toggle_phone
## (autoload/ui_manager.gd); the "player" group, Player.peer_id, is_dead(), is_downed() and ragdoll_grab_position()
## (player/player.gd); Viewport.get_camera_3d / get_mouse_position / warp_mouse; UITheme (ui/ui_theme.gd),
## JuicyButton (ui/juicy_button.gd), InputHints.make_keycap (ui/input_hints.gd) and JuicyWindow.allows_movement
## (ui/juicy_window.gd).

const RADIAL := &"hood_rp_quick"             # Z: the Quick menu ring
const NUMBER_WINDOW := &"hood_rp_number_given"
const QUICK := &"hood_rp_quick"       # Z by default (parts/binds.gd, rebindable)
const BIND_PREFIX := "hood_rp_"
const REACH := 3.0             # metres, the server's range for handshakes, ID cards and numbers
const AIM_CONE := 0.6          # radians either side of where the camera looks (~35 degrees)
const CHEST := Vector3(0, 1.2, 0)
const CONTACT_NAME_MAX := 24   # hood_rp_server modules/texts.gd CONTACT_NAME_MAX
## Ids that have a home elsewhere (KEYS: F5 CONTROLS; cases and hires: Jobs > Courier on the phone; the old F5 rows:
## the menu's ME, F7, H, F2). Refused by add(), as is every "self" entry.
const MOVED_OUT := ["keys", "my_cases", "my_hires", "describe", "my_id", "hands_up", "radio"]
## Player actions that are crimes: never on a police phone (an entry may also say `illegal: true`).
const ILLEGAL := ["rob", "grab", "kidnap_shield", "kidnap_car"]
## At most this many slices on one ring; past that the last one is MORE.
const MAX_SLICES := 8
const MORE_ID := "more"
const POLICE_APP := "hood_rp_police"   # views/police.gd APP_ID
## The radial: ring size, the ellipse the slices sit on, one slice's size, and the mouse distance from the middle
## below which nothing is picked.
const RING_SIZE := Vector2(660, 420)
const RING_RADIUS := Vector2(220, 150)
const SLICE_SIZE := Vector2(210, 44)
const DEADZONE := 40.0
const FOLLOW_EVERY := 0.2      # seconds between two looks at who is in reach while the ring is open
## No ring in these states (J98); the shared table that names each ("downed" is the game's own).
const TIED := ["downed", "cuffed", "surrendered", "held"]
const TIED_TABLES := {"cuffed": "cuffed", "surrendered": "surrendered", "held": "kidnap"}

var hood
var net: Node
var _actions := {}             # id -> entry (see add)
var _slice_reg := {}           # id -> entry (see add_slice)
var _no_target := {}           # id -> {fn: Callable() -> bool, can: Callable() -> bool} (see on_no_target)
var _radial_box: VBoxContainer
var _ring: Control
var _slices: Array = []        # [{id, button, angle, off}] on the radial now
var _picked := ""              # the slice the mouse points at ("" = none)
var _levels: Array = [{"page": "top", "depth": 0}]   # the ring shown is the last; a right click pops one
var _target := 0               # the player aimed at when the radial opened (0 = nobody)
var _held := false             # Z is still down since it opened the radial
var _down := ""                # the slice the left button went down on
var _leaving := false          # to be closed as soon as no mouse button is down
var _follow_left := 0.0
var _sub_shown := ""           # INTERACT's second line as drawn
var test_facts := {}           # the self-test only: facts() laid over ours
var _given := {}               # the number in the "Phone number" window {from, face, number}
var _given_box: VBoxContainer
var _given_name: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_interact", self)
	hood.ui.window(RADIAL, "Quick menu", _build_radial, {"width": int(RING_SIZE.x) + 40, "on_open": _on_radial_open,
		"on_close": _on_radial_close})
	hood.ui.window(NUMBER_WINDOW, "Phone number", _build_given, {"width": 400, "on_open": _on_given_open,
		"on_close": func(_w: Node) -> void: _given = {}})
	net.on("number_given", _on_number_given)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			hood.ui.close(RADIAL)
			hood.ui.close(NUMBER_WINDOW))
	_add_builtins()
	_add_builtin_slices()


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_interact") and Engine.get_meta(&"hood_rp_interact") == self:
		Engine.remove_meta(&"hood_rp_interact")


# ------------------------------------------------------------------ actions on another player

func add(id: String, entry: Dictionary) -> void:
	if MOVED_OUT.has(id) or String(entry.get("who", "")) != "player":
		return   # one home per thing: these live in the F5 menu, on a key of their own or on the phone
	var e := entry.duplicate()
	var old: Dictionary = _actions.get(id, {})
	if not e.has("order"):
		e["order"] = int(old.get("order", 100 + _actions.size()))
	e["id"] = id
	_actions[id] = e
	_redraw()


func remove(id: String) -> void:
	_actions.erase(id)
	_redraw()


## INTERACT with nobody in front: `fn` may take it instead of the "Nobody in front of you" toast. `can()` says
## whether it would now (INTERACT is greyed out while nothing can).
func on_no_target(id: String, fn: Callable, can: Callable = Callable()) -> void:
	if fn.is_valid():
		_no_target[id] = {"fn": fn, "can": can}
	else:
		_no_target.erase(id)


## The entries shown now for "player" (the INTERACT ring), in order. "self" is always empty now.
func entries(who: String) -> Array:
	return _list(who)


func _add_builtins() -> void:
	add("introduce", {"label": "INTRODUCE YOURSELF", "who": "player", "order": 10, "feature": "intros",
		"run": func(peer: int) -> void: _ask("intro_offer", peer)})
	add("show_id", {"label": "SHOW ID CARD", "who": "player", "order": 20,
		"run": func(peer: int) -> void: _ask("card_show", peer)})
	add("show_licences", {"label": "SHOW LICENCES", "who": "player", "order": 25, "feature": "careers",
		"run": func(peer: int) -> void: _ask("licence_show", peer)})
	add("give_number", {"label": "GIVE YOUR NUMBER", "who": "player", "order": 30, "feature": "messages",
		"run": func(peer: int) -> void: _ask("number_give", peer)})
	# cargo cases and courier hires (views/cases.gd; the server checks the courier, the cases and the range)
	# J22: HIRE TO MOVE is gone; deliveries are booked on the phone (Jobs > Courier > My cases).
	add("case_access", {"label": "GIVE CASE ACCESS", "who": "player", "order": 45, "feature": "cargo_cases",
		"run": func(peer: int) -> void: _cases_call(&"give_access", peer)})
	# J22 follow-up: give your case to the person in front (they accept or decline); an officer on duty demands a
	# locked case be unlocked; the chip and pin reader held out to the person in front (views/card_reader.gd)
	add("case_gift", {"label": "GIVE YOUR CASE", "who": "player", "order": 46, "feature": "cargo_cases",
		"run": func(peer: int) -> void: _cases_call(&"gift_to", peer)})
	add("case_demand", {"label": "DEMAND CASE UNLOCK", "who": "player", "order": 47, "feature": "cargo_cases",
		"police_only": true, "run": func(peer: int) -> void: _cases_call(&"demand_unlock", peer)})
	add("card_reader", {"label": "CHIP AND PIN", "who": "player", "order": 50,
		"run": func(peer: int) -> void: _view_call(&"hood_rp_card_reader", &"hold_out", [peer])})
	# replaced by views/robbery.gd (feature `robbery`; SEARCH also with `downed`, the loot) once it registers
	add("search", {"label": "SEARCH", "who": "player", "order": 60, "soon": true})
	add("rob", {"label": "ROB", "who": "player", "order": 70, "soon": true, "illegal": true})
	add("give_item", {"label": "GIVE ITEM", "who": "player", "order": 85, "soon": true})


## views/cases.gd, through its Engine meta (nothing happens if that view is missing).
func _cases_call(method: StringName, peer: int) -> void:
	var view = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if view != null and view.has_method(method):
		view.call(method, peer)


func _ask(channel: String, peer: int) -> void:
	if net.request(channel, {"to": peer}):
		hood.log_info("interact: %s sent to peer %d" % [channel, peer], "hood_rp")


func _run(id: String) -> void:
	var e: Dictionary = _actions.get(id, {})
	var run: Variant = e.get("run")
	if bool(e.get("soon", false)) or not run is Callable or not (run as Callable).is_valid():
		return
	if _illegal_here(id, e):
		return
	var peer := _target
	if peer <= 0:
		return
	hood.ui.close(RADIAL)
	(run as Callable).call(peer)


## Entries for "player" or "self" that apply on this server and to us, in order.
func _list(who: String) -> Array:
	var out: Array = []
	for e: Dictionary in _actions.values():
		if String(e.get("who", "")) != who:
			continue
		var feature := String(e.get("feature", ""))
		if feature != "" and not net.feature_on(feature):
			continue
		if _illegal_here(String(e.get("id", "")), e):
			continue
		if bool(e.get("police_only", false)) and not police_phone():
			continue
		var show: Variant = e.get("show")
		if show is Callable and (show as Callable).is_valid() and not bool((show as Callable).call()):
			continue
		out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	return out


## A crime offered on a police phone: never.
func _illegal_here(id: String, e: Dictionary) -> bool:
	return (ILLEGAL.has(id) or bool(e.get("illegal", false))) and police_phone()


## Anyone in the force (views/phone_layout.gd police_phone(): on duty or off).
func police_phone() -> bool:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout != null and is_instance_valid(layout) and layout.has_method(&"police_phone") \
		and bool(layout.call(&"police_phone"))


func _redraw() -> void:
	if _is_open(RADIAL):
		_refresh_radial()


# ------------------------------------------------------------------ the Quick menu slices

func add_slice(id: String, entry: Dictionary) -> void:
	if id == "" or id == MORE_ID:
		return
	var e := entry.duplicate()
	var old: Dictionary = _slice_reg.get(id, {})
	if not e.has("order"):
		e["order"] = int(old.get("order", 100 + _slice_reg.size()))
	e["id"] = id
	_slice_reg[id] = e
	_redraw()


func remove_slice(id: String) -> void:
	_slice_reg.erase(id)
	_redraw()


func _add_builtin_slices() -> void:
	add_slice("interact", {"label": "INTERACT", "order": 10, "stays": true, "run": _interact,
		"ready": _interact_ready, "sub": _interact_sub})
	add_slice("phone", {"label": "PHONE", "key": "toggle_phone", "order": 20, "run": func() -> void: _open_phone("")})
	add_slice("radio", {"label": "RADIO", "key": "radio_menu", "order": 30, "feature": "voice_radio",
		"run": func() -> void: _view_call(&"hood_rp_radio", &"open_window")})
	add_slice("main_menu", {"label": "HOOD RP MENU", "key": "main_menu", "order": 40, "run": _open_main_menu})
	add_slice("id_card", {"label": "ID CARD", "key": "id_card", "order": 50,
		"run": func() -> void: _view_call(&"hood_rp_id_card", &"open_own")})
	add_slice("kit", {"label": "KIT", "key": "", "order": 55, "feature": "kit", "police": "never",
		"show": func() -> bool: return _meta(&"hood_rp_kit") != null,
		"sub": func() -> String: return String(_meta(&"hood_rp_kit").call(&"menu_label")) if _meta(&"hood_rp_kit") != null else "",
		"run": func() -> void: _view_call(&"hood_rp_kit", &"toggle")})
	add_slice("police_app", {"label": "POLICE APP", "key": "toggle_phone", "order": 60, "feature": "police",
		"police": "only", "run": func() -> void: _open_phone(POLICE_APP)})
	# the MORE ring: the other menus with a key of their own
	add_slice("my_character", {"label": "MY CHARACTER", "key": "", "order": 110, "group": "more",
		"run": func() -> void: _view_call(&"hood_rp_main_menu", &"open_tab", ["me"])})
	add_slice("report", {"label": "REPORT", "key": "report", "order": 120, "group": "more",
		"run": func() -> void: _view_call(&"hood_rp_main_menu", &"open_tab", ["report"])})
	add_slice("admin", {"label": "ADMIN", "key": "admin", "order": 130, "group": "more", "show": _is_staff,
		"run": func() -> void: _view_call(&"hood_rp_admin", &"open_panel")})


## INTERACT: the actions ring on the player in front, else a no-target hook (a dead body), else a toast.
func _interact() -> void:
	if _target > 0:
		_levels.append({"page": "player", "depth": 0})
		_picked = ""
		_refresh_radial()
		_center_mouse.call_deferred()
		return
	hood.ui.close(RADIAL)
	var ids: Array = _no_target.keys()
	ids.sort()
	for id: Variant in ids:
		var fn: Callable = (_no_target[id] as Dictionary)["fn"]
		if fn.is_valid() and bool(fn.call()):
			return
	hood.ui.toast(hood.t("Nobody in front of you. Look at a player within 3 m."), 0)


func _interact_ready() -> bool:
	if _target > 0:
		return true
	for hook: Dictionary in _no_target.values():
		var can: Callable = hook["can"]
		if can.is_valid() and bool(can.call()):
			return true
	return false


func _interact_sub() -> String:
	if _target > 0:
		return _target_name(_target)
	var nobody: String = hood.t("Nobody in front")
	return hood.t("Something in front") if _interact_ready() else nobody


func _is_staff() -> bool:
	var admin: Object = _meta(&"hood_rp_admin")
	return admin != null and String(admin.get(&"role")) != ""


func _open_main_menu() -> void:
	var menu: Object = _meta(&"hood_rp_main_menu")
	if menu != null and menu.has_method(&"open_tab"):
		menu.call(&"open_tab", String(menu.get(&"tab")))


## The game's phone key, then (police) an app on it.
func _open_phone(app: String) -> void:
	var w = UIManager.find_window(&"phone")
	if w == null or not w.is_open:
		UIManager.toggle_phone()
	if app == "":
		return
	for i in 3:
		await get_tree().process_frame
	w = UIManager.find_window(&"phone")
	var layout: Object = _meta(&"hood_rp_phone")
	if w != null and w.is_open and layout != null and layout.has_method(&"open_app"):
		layout.call(&"open_app", w, app)


func _view_call(meta: StringName, method: StringName, args: Array = []) -> void:
	var view: Object = _meta(meta)
	if view != null and view.has_method(method):
		view.callv(method, args)


func _meta(name: StringName) -> Object:
	var o: Object = Engine.get_meta(name) if Engine.has_meta(name) else null
	return o if o != null and is_instance_valid(o) else null


## A registry slice that shows for us now.
func _slice_shows(e: Dictionary) -> bool:
	var feature := String(e.get("feature", ""))
	if feature != "" and not net.feature_on(feature):
		return false
	var police := police_phone()
	if bool(e.get("illegal", false)) and police:
		return false
	match String(e.get("police", "")):
		"only":
			if not police:
				return false
		"never":
			if police:
				return false
	var show: Variant = e.get("show")
	if show is Callable and (show as Callable).is_valid() and not bool((show as Callable).call()):
		return false
	return true


## Every item a page offers before the MAX_SLICES cut: {id, label, sub, key, off, kind ("slice" | "player"), more}.
func _page_items(page: String) -> Array:
	var out: Array = []
	if page == "player":
		for e: Dictionary in _list("player"):
			var soon := bool(e.get("soon", false))
			out.append({"id": String(e["id"]), "label": String(e.get("label", "?")), "sub": "", "key": "",
				"off": soon, "soon": soon, "kind": "player", "more": false})
		return out
	var regs: Array = _slice_reg.values().filter(_slice_shows)
	regs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := 1 if String(a.get("group", "main")) == "more" else 0
		var gb := 1 if String(b.get("group", "main")) == "more" else 0
		return ga < gb if ga != gb else int(a["order"]) < int(b["order"]))
	for e: Dictionary in regs:
		var ready: Variant = e.get("ready")
		var off: bool = bool(e.get("soon", false)) or (ready is Callable and (ready as Callable).is_valid()
			and not bool((ready as Callable).call()))
		var sub_fn: Variant = e.get("sub")
		var sub := String((sub_fn as Callable).call()) if sub_fn is Callable and (sub_fn as Callable).is_valid() else ""
		out.append({"id": String(e["id"]), "label": String(e.get("label", "?")), "sub": sub,
			"key": String(e.get("key", "")), "off": off, "soon": bool(e.get("soon", false)), "kind": "slice",
			"more": String(e.get("group", "main")) == "more"})
	return out


## The items of a page at a MORE depth, cut to MAX_SLICES (the last one MORE when anything is left over).
func _ring_items(page: String, depth: int) -> Array:
	var items := _page_items(page)
	for i in depth + 1:
		var first: Array = items.filter(func(it: Dictionary) -> bool: return not bool(it["more"]))
		var extra: Array = items.filter(func(it: Dictionary) -> bool: return bool(it["more"]))
		var shown: Array
		var rest: Array
		if extra.is_empty() and first.size() <= MAX_SLICES:
			shown = first
			rest = []
		else:
			var keep := mini(first.size(), MAX_SLICES - 1)
			shown = first.slice(0, keep)
			rest = first.slice(keep)
			for it: Dictionary in extra:
				var copy := it.duplicate()
				copy["more"] = false   # one MORE ring down, it is an ordinary slice
				rest.append(copy)
			shown.append({"id": MORE_ID, "label": "MORE", "sub": "", "key": "", "off": false, "soon": false,
				"kind": "more", "more": false})
		if i == depth:
			return shown
		items = rest
	return []


## The slice ids a ring shows now (page "top" or "player"; depth 1 is its MORE ring). No window needed.
func ring_ids(page: String = "top", depth: int = 0) -> Array:
	var out: Array = []
	for it: Dictionary in _ring_items(page, depth):
		out.append(String(it["id"]))
	return out


## The slice ids drawn now (the self-test).
func shown_ids() -> Array:
	var out: Array = []
	for s: Dictionary in _slices:
		out.append(String(s["id"]))
	return out


## Open the radial on "top", "more" (the top ring's MORE) or "player" (the actions on _target).
func open_page(page: String) -> void:
	match page:
		"more":
			_levels = [{"page": "top", "depth": 0}, {"page": "top", "depth": 1}]
		"player":
			_levels = [{"page": "top", "depth": 0}, {"page": "player", "depth": 0}]
		_:
			_levels = [{"page": "top", "depth": 0}]
	if _is_open(RADIAL):
		_picked = ""
		_refresh_radial()
	else:
		hood.ui.open(RADIAL)


## Up one ring (a right click on a second ring). Nothing on the top ring.
func _back() -> void:
	if _levels.size() <= 1:
		return
	_levels.pop_back()
	_picked = ""
	_refresh_radial()
	_center_mouse.call_deferred()


## A slice was clicked or Z let go over it.
func _activate(id: String) -> void:
	var item := _item(id)
	if item.is_empty() or bool(item["off"]):
		return
	match String(item["kind"]):
		"more":
			var level: Dictionary = _levels[-1]
			_levels.append({"page": String(level["page"]), "depth": int(level["depth"]) + 1})
			_picked = ""
			_refresh_radial()
			_center_mouse.call_deferred()
		"player":
			_run(id)
		_:
			var e: Dictionary = _slice_reg.get(id, {})
			var run: Variant = e.get("run")
			if not run is Callable or not (run as Callable).is_valid():
				return
			if bool(e.get("stays", false)):
				(run as Callable).call()
				return
			hood.ui.close(RADIAL)
			(run as Callable).call_deferred()   # the radial's window is gone first, so the next one takes focus


func _item(id: String) -> Dictionary:
	var level: Dictionary = _levels[-1]
	for it: Dictionary in _ring_items(String(level["page"]), int(level["depth"])):
		if String(it["id"]) == id:
			return it
	return {}


# ------------------------------------------------------------------ the keys and the target

func _unhandled_input(event: InputEvent) -> void:
	if not net.active:
		return
	if InputMap.has_action(QUICK) and event.is_action_pressed(QUICK) and not event.is_echo():
		_press_z()


## While the radial is open (read in _input, before its window): a left click runs the slice the mouse points at
## (shown pressed) when the button comes up, a right click goes up one ring, and letting go of Z closes everything.
func _input(event: InputEvent) -> void:
	if not _is_open(RADIAL):
		_held = false
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and _levels.size() > 1:
			get_viewport().set_input_as_handled()
			_back()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			if mb.pressed:
				_down = _picked
				return
			var id := _down
			_down = ""
			if id != "" and id == _picked and not _leaving:
				_activate(id)
		return
	if _held and InputMap.has_action(QUICK) and event.is_action_released(QUICK):
		_held = false
		get_viewport().set_input_as_handled()
		_close()


## Closes the ring, but not while a mouse button is down: _process does it once it is up.
func _close() -> void:
	_leaving = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not _leaving:
		hood.ui.close(RADIAL)


func _press_z() -> void:
	if _is_open(RADIAL):
		_close()
		get_viewport().set_input_as_handled()
		return
	if not _can_open():
		return
	get_viewport().set_input_as_handled()
	_target = target_peer()
	_levels = [{"page": "top", "depth": 0}]
	_held = true
	hood.ui.open(RADIAL)


func _can_open() -> bool:
	return tied_by(facts()) == "" and not UIManager.is_chat_composing() and UIManager.gameplay_has_focus() and not _phone_typing()


## Why the ring stays shut ("" = it opens): TIED in order, for {fact: bool}. The server refuses the ring's asks in the
## same states (hood_rp_server modules/interact.gd).
static func tied_by(now: Dictionary) -> String:
	for fact: String in TIED:
		if bool(now.get(fact, false)):
			return fact
	return ""


## The TIED facts about us now. `test_facts` (the self-test) are laid over them.
func facts() -> Dictionary:
	var out := {}
	var me: Variant = UIManager.local_player
	if me is Player and is_instance_valid(me):
		var p := me as Player
		out["downed"] = p.is_dead()
		for fact: String in TIED_TABLES:
			var table: Variant = net.shared(String(TIED_TABLES[fact]), {})
			out[fact] = table is Dictionary and (table as Dictionary).has(str(p.peer_id))
	out.merge(test_facts, true)
	return out


## A key as the game writes it (parts/binds.gd), `fallback` if that part is missing.
func _key_text(id: String, fallback: String) -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text(id)) if binds != null and binds.has_method(&"key_text") else fallback


## The InputMap action a slice's key names: our own bind (hood_rp_<id>) or a game action. "" if neither exists.
func _key_action(key: String) -> String:
	if key == "":
		return ""
	if InputMap.has_action(StringName(BIND_PREFIX + key)):
		return BIND_PREFIX + key
	return key if InputMap.has_action(StringName(key)) else ""


func _phone_typing() -> bool:
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.typing())


## The living (or downed) player in front of the camera within REACH metres of us: the smallest angle off the
## camera's line of sight wins, nearer breaking ties. A downed body is aimed at by its hips
## (Player.ragdoll_grab_position). 0 when nobody is there.
func target_peer() -> int:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return 0
	var cam := net.camera() as Camera3D
	var from: Vector3 = cam.global_position if cam != null else (me as Node3D).global_position + CHEST
	var look: Vector3 = -cam.global_transform.basis.z if cam != null else -(me as Node3D).global_transform.basis.z
	var best := 0
	var best_score := INF
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		# downed players count (robbery: ROB on a downed body); the dead don't
		if body == null or body == me or body.peer_id <= 0 or (body.is_dead() and not body.is_downed()):
			continue
		var aim_at := body.ragdoll_grab_position() if body.is_downed() else body.global_position + CHEST
		var feet := body.ragdoll_grab_position() if body.is_downed() else body.global_position
		var distance := (me as Node3D).global_position.distance_to(feet)
		if distance > REACH:
			continue
		var to := aim_at - from
		if to.length() < 0.01:
			continue
		var angle := look.angle_to(to)
		if angle > AIM_CONE:
			continue
		var score := angle + distance * 0.05
		if score < best_score:
			best_score = score
			best = body.peer_id
	return best


## Is this player still one the actions could aim at: in the world, not dead, within REACH metres?
func _in_reach(peer: int) -> bool:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return false
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body == null or body.peer_id != peer:
			continue
		if body.is_dead() and not body.is_downed():
			return false
		var feet := body.ragdoll_grab_position() if body.is_downed() else body.global_position
		return (me as Node3D).global_position.distance_to(feet) <= REACH
	return false


func _target_name(peer: int) -> String:
	var names = Engine.get_meta(&"hood_rp_names") if Engine.has_meta(&"hood_rp_names") else null
	var shown := String(names.name_of_peer(peer)) if names != null else ""
	return shown if shown != "" else "???"


func _is_open(window: StringName) -> bool:
	var w = UIManager.find_window(window)
	return w != null and w.is_open


# ------------------------------------------------------------------ Z: the radial

func _build_radial(box: VBoxContainer, _w: Node) -> void:
	_radial_box = box


func _on_radial_open(w: Node) -> void:
	_strip_frame(w)
	w.set(&"allows_movement", true)   # as the game's phone: read by UIManager.movement_has_focus
	_picked = ""
	_down = ""
	_leaving = false
	_follow_left = FOLLOW_EVERY
	_refresh_radial()
	_center_mouse.call_deferred()


## J18: the ring floats on its own. The window stays (it frees the mouse and blocks gameplay keys) but its backdrop
## is see-through, its panel has the game's empty style, and its title, rule and BACK button are hidden: only the
## content (the ring) shows.
func _strip_frame(w: Node) -> void:
	if w == null:
		return
	var backdrop := w.get_node_or_null(^"Backdrop") as CanvasItem
	if backdrop != null:
		backdrop.self_modulate.a = 0.0   # still catches clicks; the window's fade only tweens modulate
	var panel := w.get_node_or_null(^"Center/Panel") as PanelContainer
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", UITheme.empty())
	# hide the content's siblings (title, rule, BACK) in the column that holds it, however deep the window nests
	# that column (a Pad margin now sits between the panel and the column); never the column itself
	var content: Variant = w.get(&"content")
	if not content is Node or not panel.is_ancestor_of(content as Node):
		return
	var col: Node = (content as Node).get_parent()
	for part: Node in col.get_children():
		if part != content and part is CanvasItem:
			(part as CanvasItem).visible = false


## The mouse starts in the middle of the ring, so only a move toward a slice picks it.
func _center_mouse() -> void:
	await get_tree().process_frame
	if is_instance_valid(_ring) and _ring.is_visible_in_tree():
		get_viewport().warp_mouse(_ring_middle())
	_pick("")


## The middle of the ring in viewport pixels (the mouse's own space).
func _ring_middle() -> Vector2:
	return _ring.get_global_transform_with_canvas() * (_ring.size / 2.0)


func _on_radial_close(_w: Node) -> void:
	_held = false
	_picked = ""
	_down = ""
	_leaving = false
	_slices.clear()
	_levels = [{"page": "top", "depth": 0}]


func _refresh_radial() -> void:
	if not is_instance_valid(_radial_box):
		return
	for child in _radial_box.get_children():
		_radial_box.remove_child(child)
		child.queue_free()
	_slices.clear()
	_sub_shown = _interact_sub()
	var level: Dictionary = _levels[-1]
	var page := String(level["page"])
	_ring = Control.new()
	_ring.name = "Ring"
	_ring.custom_minimum_size = RING_SIZE
	_ring.mouse_filter = Control.MOUSE_FILTER_PASS
	_radial_box.add_child(_ring)
	var middle := RING_SIZE / 2.0
	var head: VBoxContainer
	if page == "player":
		head = _head("Looking at", _target_name(_target))
	elif _target > 0:
		head = _head("Looking at", _target_name(_target))
	else:
		head = _head("HOOD RP", hood.t("More") if int(level["depth"]) > 0 else hood.t("Quick menu"))
	head.custom_minimum_size = Vector2(SLICE_SIZE.x, 0)
	head.size = Vector2(SLICE_SIZE.x, 60)
	head.position = middle - head.size / 2.0
	for l: Node in head.get_children():
		if l is Label:
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			(l as Label).custom_minimum_size = Vector2(SLICE_SIZE.x, 0)
	_ring.add_child(head)
	var list := _ring_items(page, int(level["depth"]))
	var n := list.size()
	for i in n:
		var it: Dictionary = list[i]
		var angle := -PI / 2.0 + TAU * float(i) / float(maxi(n, 1))   # clockwise from the top
		var b := _slice_button(it)
		b.position = middle + Vector2(cos(angle), sin(angle)) * RING_RADIUS - SLICE_SIZE / 2.0
		b.mouse_entered.connect(_pick.bind(String(it["id"])))
		_ring.add_child(b)
		_slices.append({"id": String(it["id"]), "button": b, "angle": angle, "off": bool(it["off"])})
	var z := _key_text("quick", "Z")
	var hint: String = hood.t("Hold %s and click a slice. Let go of %s to close.") % [z, z]
	if _levels.size() > 1:
		hint += " " + hood.t("Right click goes back.")
	var h := _label(hint, UITheme.FONT_SM, UITheme.TEXT_MUTED)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.custom_minimum_size = Vector2(RING_SIZE.x, 0)
	_radial_box.add_child(h)
	_pick(_picked)


## While the radial shows: the slice in the mouse's direction from the middle is picked.
func _process(delta: float) -> void:
	if _slices.is_empty() or not is_instance_valid(_ring) or not _ring.is_visible_in_tree():
		return
	if tied_by(facts()) != "":
		hood.ui.close(RADIAL)   # cuffed, surrendered, downed or held while it was open
		return
	if _leaving:
		_close()
		return
	_follow_left -= delta
	if _follow_left <= 0.0:
		_follow_left = FOLLOW_EVERY
		_follow()
		if _leaving or _slices.is_empty():
			return
	var off := get_viewport().get_mouse_position() - _ring_middle()
	if off.length() < DEADZONE:
		if _picked != "" and not _hovered(_picked):
			_pick("")
		return
	var aim := atan2(off.y / RING_RADIUS.y, off.x / RING_RADIUS.x)   # on the ellipse, as the slices are placed
	var best := ""
	var best_gap := INF
	for s: Dictionary in _slices:
		if bool(s["off"]):
			continue
		var gap := absf(angle_difference(aim, float(s["angle"])))
		if gap < best_gap:
			best_gap = gap
			best = String(s["id"])
	if best != _picked:
		_pick(best)


## You walk while the ring is open. INTERACT's ring is about one player: out of reach, it closes. The first ring stays, and
## its INTERACT takes whoever is in front now.
func _follow() -> void:
	var lost := _target > 0 and not _in_reach(_target)
	if String((_levels[-1] as Dictionary)["page"]) == "player":
		if lost:
			hood.ui.toast(hood.t("They are too far away."), 0)
			_close()
		return
	if lost:
		_target = 0
	if _target == 0:
		_target = target_peer()
	if _interact_sub() != _sub_shown:
		_refresh_radial()


func _hovered(id: String) -> bool:
	for s: Dictionary in _slices:
		if String(s["id"]) == id and is_instance_valid(s["button"]):
			return (s["button"] as Button).is_hovered()
	return false


## Shows `id` pressed (the item row's own pressed look) and every other slice not.
func _pick(id: String) -> void:
	_picked = ""
	for s: Dictionary in _slices:
		var b: Button = s["button"]
		if not is_instance_valid(b):
			continue
		var on: bool = String(s["id"]) == id and not bool(s["off"])
		b.set_pressed_no_signal(on)
		if on:
			_picked = id


# ------------------------------------------------------------------ pieces

## Caption over a line, like the ID card's fields (small muted title-font caption).
func _head(caption: String, line: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	var cap: String = hood.t(caption)
	v.add_child(_label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var l := _label(line, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(320, 0)
	v.add_child(l)
	return v


## One slice: the game's item row (UITheme.apply_item_button) on a JuicyButton for its sounds, with the slice's key
## in the game's key cap (white text) before its label. Player actions are named Action_<id>, the rest Slice_<id>.
## Greyed: the row's own disabled look ("coming soon" after the label when it is one).
func _slice_button(it: Dictionary) -> Button:
	var b := JuicyButton.new()
	var off := bool(it["off"])
	var kind := String(it["kind"])
	b.name = ("Action_" if kind == "player" else "Slice_") + String(it["id"])
	b.text = ""
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.custom_minimum_size = SLICE_SIZE
	b.size = SLICE_SIZE
	b.clip_contents = true
	UITheme.apply_item_button(b)
	b.disabled = off
	b.play_sound = not off   # no hover sound on a slice that does nothing now
	if not off:
		b.pressed.connect(_activate.bind(String(it["id"])))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	b.add_child(row)
	var action := _key_action(String(it["key"]))
	if action != "":
		var cap: Control = InputHints.make_keycap(action, UITheme.FONT_SM)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cap.modulate.a = 0.5 if off else 1.0
		row.add_child(cap)
	var text: String = hood.t(String(it["label"]))
	if bool(it.get("soon", false)):
		var later: String = hood.t("coming soon")
		text = "%s   (%s)" % [text, later]
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -2)
	words.add_child(_label(text, UITheme.FONT_MD, UITheme.TEXT_MUTED if off else UITheme.TEXT, true))
	if String(it["sub"]) != "":
		words.add_child(_label(String(it["sub"]), UITheme.FONT_SM, UITheme.TEXT_MUTED))
	for l: Node in words.get_children():
		(l as Label).clip_text = true
		(l as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if action != "" else HORIZONTAL_ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	return b


## A label in the game's own fonts (UITheme.make_label); server values are never machine-translated.
func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ------------------------------------------------------------------ a number given to you

func _on_number_given(data: Variant) -> void:
	if not data is Dictionary or String(data.get("number", "")) == "":
		return
	var face := String(data.get("face", ""))
	if face == "":
		face = "Someone"
	hood.log_info("number_given from peer %d" % int(data.get("from", 0)), "hood_rp")
	var w = UIManager.find_window(NUMBER_WINDOW)
	var open: bool = w != null and w.is_open
	if UIManager.has_blocking_window() and not open:
		hood.ui.toast(hood.t("%s gives you their number: %s.") % [face, String(data["number"])], 0)
		return
	_given = (data as Dictionary).duplicate()
	_given["face"] = face
	if open:
		_on_given_open(w)
	else:
		hood.ui.open(NUMBER_WINDOW)


func _build_given(box: VBoxContainer, _w: Node) -> void:
	_given_box = box


func _on_given_open(_w: Node) -> void:
	if not is_instance_valid(_given_box):
		return
	for child in _given_box.get_children():
		_given_box.remove_child(child)
		child.queue_free()
	_given_name = null
	if _given.is_empty():
		_given_box.add_child(hood.ui.text("Nobody gave you a number.", true))
		return
	var line: String = hood.t("%s gives you their number.") % String(_given["face"])
	var l := _label(line, UITheme.FONT_MD, UITheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	_given_box.add_child(l)
	_given_box.add_child(_label(String(_given["number"]), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
	_given_box.add_child(_label(hood.t("SAVE AS"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	_given_name = LineEdit.new()
	_given_name.max_length = CONTACT_NAME_MAX
	_given_name.placeholder_text = hood.t("A name for this contact")
	var names = Engine.get_meta(&"hood_rp_names") if Engine.has_meta(&"hood_rp_names") else null
	var from := int(_given.get("from", 0))
	if names != null and from > 0 and bool(names.knows_peer(from)):
		_given_name.text = String(names.name_of_peer(from)).left(CONTACT_NAME_MAX)
	_given_name.text_submitted.connect(func(_t: String) -> void: _save_given())
	_given_box.add_child(_given_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("SAVE CONTACT", _save_given))
	row.add_child(hood.ui.button("NOT NOW", func() -> void: hood.ui.close(NUMBER_WINDOW)))
	_given_box.add_child(row)
	_given_name.grab_focus.call_deferred()


func _save_given() -> void:
	if _given.is_empty() or not is_instance_valid(_given_name):
		return
	var nick := _given_name.text.strip_edges()
	if nick == "":
		hood.ui.toast("Type a name for this contact.", 2)
		return
	if net.request("text_contact", {"with": String(_given["number"]), "name": nick}):
		hood.log_info("text_contact sent for a given number", "hood_rp")
		hood.ui.close(NUMBER_WINDOW)
