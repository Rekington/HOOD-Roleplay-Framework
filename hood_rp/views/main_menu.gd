extends Node
## The HOOD RP menu (F5; F3 until J81). MIT, by Rekington. Design: docs/research/menus_voice_hud_and_kastel_quest.md section 1.
##
## The one form menu (docs/interact_menu.md "Where everything lives"): out of character things that are better as a
## form. What your character does in the world is on the phone, on the Z radial or on a key of its own (H, L, F2,
## F7), not here. Four tabs:
##   ME        your character's name and card number, how strangers see you, EDIT DESCRIPTION (views/intros.gd,
##             feature `intros`; its only home since 2026-12-10), MY ID CARD (a link to the F7 card, views/id_card.gd)
##             and a few numbers (stats_get / stats, feature `statistics`). ME is the menu's first page; F5 opens
##             the menu where it was left (J81: the menu moved from F3 to F5 and the ME key went).
##   CONTROLS  every HOOD RP key, what it does, CHANGE / HOLD or TOGGLE / RESET ALL and KEY GUIDE (parts/binds.gd
##             build_keys).
##   GUIDE     KEY GUIDE (the key table for new players, hood_rp/keys.json through parts/binds.gd open_guide), then a
##             short plain explanation per system (GUIDE), written for players.
##   REPORT    a one line report to the staff, sent as the chat line "/report <text>" (the server's reports module
##             keeps it out of the chat, saves it and answers with a toast). F8 opens the menu on this tab.
## The radio's settings have one home, the radio window (F2, views/radio.gd); the RADIO tab that only opened it is
## gone, the GUIDE says where it is. Every function key stays a shortcut to its own screen.
##
## F3 and the game's debug menu: the game binds F3 to its action debug_menu, which only opens the debug window with
## Settings "Debug Tools" on (autoload/dev_tools.gd: debug_menu pressed and GameConfig.debug_tools_on()). Our menu is
## on F5 now; a player who moves it back to F3 shares it: with Debug Tools on, a press of our key that is also
## debug_menu is left alone (not handled), so the debug menu keeps working; the first time this happens a toast says
## the menu also opens from F8 and can be moved in CONTROLS. parts/binds.gd lets main_menu share F3 with debug_menu
## only (SHARES_GAME_ACTION), so F3 is not shown red.
##
## Only on an RP server (net.active), like every other HOOD RP key. Keys are the InputMap actions hood_rp_main_menu
## (F5) and hood_rp_report (F8, REPORT) (parts/binds.gd, rebindable).
##
## For the self-test and other views: Engine.get_meta(&"hood_rp_main_menu") is this node.
##   open_tab(tab)   open the menu on a tab ("me", "controls", "guide", "report")
##   tab -> String   the tab shown
##
## Game pieces used: hood.ui.window / open / close / toast / rule (loader api/ui.gd, the game's JuicyWindow);
## UITheme labels, item rows and text buttons, JuicyButton (ui/ui_theme.gd, ui/juicy_button.gd), the same pieces as
## the admin and interact windows; UIManager.find_window / gameplay_has_focus / is_chat_composing /
## submit_player_chat (autoload/ui_manager.gd); GameConfig.debug_tools_on() (autoload/game_config.gd).

const MOD := "hood_rp"
const WINDOW := &"hood_rp_main_menu"
const ACTION := &"hood_rp_main_menu"     # F5 by default (parts/binds.gd)
const REPORT_ACTION := &"hood_rp_report" # F8 by default
const GAME_DEBUG_ACTION := &"debug_menu"
const DESCRIBE_WINDOW := &"hood_rp_describe"   # views/intros.gd
const TABS := [["me", "ME"], ["controls", "CONTROLS"], ["guide", "GUIDE"], ["report", "REPORT"]]
## The game's chat line is 140 characters (hud_chat.gd MAX_CHARS); "/report " takes 8.
const REPORT_MAX := 130
## The numbers on the ME tab, from the Statistics app's answer: [stat, label].
const ME_STATS := [["playtime", "Playtime"], ["money_earned", "Money earned"], ["jobs_done", "Jobs done"],
	["distance_driven", "Distance driven"]]
## What each key does, under its row in CONTROLS. Ids from parts/binds.gd ACTIONS; a key without a line here just
## shows its name.
const ABOUT := {
	"main_menu": "This menu: ME (your character), your keys, the guide and reports.",
	"quick": "Hold for the Quick menu ring: point at a slice with the mouse and click. INTERACT holds the actions on the player in front of you (introduce yourself, show your card, give your number and more); the phone, radio, this menu, your ID card and KIT are there too.",
	"id_card": "Your ID card. SHOW holds it out to the nearest player.",
	"hands_up": "Tap: hands up or down (you can only walk). Hold: surrender. Mash while held: struggle free.",
	"door_lock": "Lock or unlock the door of a place you lease, or your car.",
	"give_up": "Hold it while down to give up and respawn, after a short wait.",
	"radio_menu": "The radio window: channels, mute and volume. The only place for radio settings.",
	"phone_search": "Takes out your phone on its quick search: type an app, a page or an action and press Enter. Press it again to go back.",
	"voice_ptt": "Talk to the people near you. Mouse 4 works too. HOLD or TOGGLE: hold the key, or press once to start and again to stop.",
	"radio_ptt": "Talk on your radio channel. Mouse 5 works too. HOLD or TOGGLE as for voice.",
	"report": "Report a problem to the staff (the REPORT tab of this menu).",
	"admin": "The staff panel. Staff only.",
	"case_open": "Open the cargo case you look at. Locked, it asks for the code. With computing tools in your hand: open or test a computer.",
	"case_send": "Send the case you look at or carry to your bank with a courier. Your phone shows the price first.",
	"build_tilt": "In build mode, hold it and use the wheel to tilt the piece forward or back; with Shift, left or right; with Alt, in fine steps. Hold it and press R to set it level. Seats, beds, racks, storage and wall pieces stay level.",
	"herald_next": "While you read the Herald: the next page. The mouse wheel does the same. Right click takes the paper closer.",
	"herald_prev": "While you read the Herald: a page back. Left click or Esc puts the paper away.",
}
## The GUIDE tab: [title, lines]. Plain words for players: what it is and how to start. No dashes.
const GUIDE := [
	["First steps", [
		"Take out your phone. The first one is free, and without one in your pockets there are no apps.",
		"KASTEL rings you soon after. Say you're new and they show you the city, one step at a time, and pay for each.",
		"The quest list always shows the next step and what it pays. Then you pick a path: Police, Enterprise or Criminal.",
		"Asked too much at once? Contacts, KASTEL Network answers questions about the city at any time.",
	]],
	["Jobs", [
		"Open the Jobs app on your phone to pick a legal job: Courier, Maintenance, Trash Collector, Locksmith or Cabbie.",
		"Each job has three levels. Work earns XP, and each level opens better work and pay.",
		"Each level needs its licence from Careers. Your first licence is free.",
		"Couriers, trash collectors, cabbies and locksmiths start at the job's depot. The Jobs app says where, and how you are paid.",
		"Maintenance starts in the app: go on duty and broken lights and power faults are marked. Faults only come while somebody is on duty.",
	]],
	["Leases", [
		"Rent a flat or a garage in the Leases app, paid with the cash in your pockets, one game day at a time.",
		"Renew to add days. You can hold two places at once.",
		"A game day is 12 real minutes, and it runs while you are away. Pay for the days you need.",
		"Press L at the door to lock or unlock it. Only you build inside. Its doors and storage open for you, and for whoever carries a key to it.",
		"When a lease ends, what was inside goes to your vault at the bank.",
	]],
	["House keys", [
		"The clerk at the hardware store copies a key to a home you lease. Three keys to a home at most.",
		"A key opens the doors and the storage for whoever carries it, so mind who gets one. It doesn't let them build.",
		"Lost one? In Leases, Keys, change the locks while you are inside. Every old key stops working.",
	]],
	["Neighbours", [
		"People live behind many doors. Stand at one, press L to knock and see who answers.",
		"Ask them: Need anything done? Some have a small job for you, paid in cash.",
	]],
	["Computers", [
		"The hardware store sells computers and parts. Place one at home and run a wire from a splitter to its power socket.",
		"Press its power button. The first time, choose a name and a made up password. Never use a real one.",
		"Forgot it? Forgot Password on the Log On box, two minutes in the chair, and only for whoever leases the place.",
		"Help, on the computer, explains windows, keys and programs. You never need a computer to get by.",
	]],
	["Network and internet", [
		"A home uses a Home Hub, a shop uses a Router. A Switch adds more sockets. Each needs power.",
		"Lay a network cable from the internet slot on the wall to the Home Hub or Router, and one on to the computer.",
		"Then open Settings, Network Map on the computer and activate broadband. You pay once. The map shows what is missing.",
		"The settings of every box are in the Network Map too. The box itself has its cables, its power and a reset button you hold.",
		"The power box in the hallway carries the lines of its floor. Open it to see your power. The hardware store sells a padlock for it.",
		"Stuck? Services, Computing has players with the LSSMD certificate. You can earn it yourself at the hardware store.",
	]],
	["Shops and bars", [
		"Many shops and bars are for sale. Leases, Businesses shows them with their price. One to a player.",
		"Go there with the cash and sign in Economy, Business management. It starts closed and empty: keep money for stock.",
		"Order goods from the till or the shop's computer. The van brings them to the back, or a courier does.",
		"No money for one yet? A shop owner can hire you, and Jobs, Courier, Shop deliveries pays you to carry their goods.",
	]],
	["Cars", [
		"Buy one at the car dealer, in cash or with FINANCE: a deposit now, the rest in payments from your bank.",
		"Press L to lock it. Vehicles, on your phone, lists your cars. Report a stolen one there.",
		"Economy, Agreements, Insurance covers a car or what is in your home.",
	]],
	["Bills and loans", [
		"Fines, treatment and payments wait in Economy, Agreements, Bills. Pay them there.",
		"After some hours in the city the bank clerk may lend you money: ask for BANK LOAN. You pay it back in five payments.",
		"The clerk also has STOCKS AND SHARES. A price can fall as well as rise.",
	]],
	["Buying and selling", [
		"Economy, Market sells to other players. Economy, Market, Auctions takes bids; the attendant on Deck Street takes what you put up.",
		"The pawnbroker keeps a box and sells what you leave in it, slowly and for less.",
		"Selling your car? Stand at it with the buyer, hold Z and pick CAR SALE.",
	]],
	["Making things", [
		"Beside a crafting bench hold Z and pick BLUEPRINTS. Each recipe says what it takes and which skill it needs.",
		"The hardware store sells parts. Skills grow with the work you do: Jobs shows them.",
		"A rack at home runs miners and printers. Mined coins go onto a wallet, and the bank clerk has those.",
	]],
	["Clothes and health", [
		"Hurt? Your medical record is in Services, and a medic's bill in Economy.",
		"Work and trouble make clothes dirty. The Spin Cycle Laundromat washes them while you wait or walk.",
	]],
	["The Herald", [
		"The Brookhatten Herald lies at the counters of gas stations and grocery shops. You read it from your pockets.",
		"The weekly has more in it. At the same counters you can write to the paper or place an ad.",
		"With a computer online you can read it in the HOOD Browser as well.",
	]],
	["Police", [
		"The police are players. NPC police are gone.",
		"Join from Contacts with a clean record and no gang. Go on and off duty in the Police app.",
		"On duty, officers get a uniform, a radio, a car and their work apps, and are paid by rank.",
		"Officers write tickets, serve warrants, cuff and arrest. Unpaid tickets become warrants.",
	]],
	["EMS", [
		"When you are hurt badly you go down instead of dying, for about five minutes.",
		"EMS or police on duty can get you up. After a short wait you can hold the give up key to respawn.",
		"Join EMS from the Police app with a clean record. On duty, every downed player rings your phone.",
	]],
	["Gangs", [
		"Start a gang from Contacts with pocket cash and invite people who are online.",
		"The Boss names the ranks and gives them their powers.",
		"Members see each other by gang nickname. Joining a gang keeps you out of the police and EMS for a while.",
		"Some shops and homes pay a gang. Who pays whom is never public.",
	]],
	["Dark web", [
		"The Dark web app is the city's hidden side: criminal contracts, heists and the Black Market.",
		"Sign up for contracts alone or for your gang; a draw hands them out.",
		"Gangs plan heists there and run them as a crew. The loot is split evenly.",
		"Police can't use it.",
	]],
	["Other work", [
		"Lenny, at the old market in the sewers, has the other kind of work. Ask him: Got other work? He pays in coins.",
		"Jobs then shows it under Other work. Police can arrest you for it, and a felony on your record keeps you out of the police.",
		"The bank won't take cash from crime. Think about where you spend it.",
	]],
	["Taxi", [
		"Call a taxi from the Services app. A player has to be driving: with nobody on duty, nobody comes. The meter charges by distance.",
		"New characters ride free for their first two hours: the city pays the driver.",
		"Cabbies go on duty from the taxi job in Jobs, in a proper taxi, and get fares from people in the street between player calls.",
	]],
	["Phone", [
		"Your phone is an item with its own number. No phone in your pockets, no apps. Your first one is free.",
		"Text and call players by number, and save them in Contacts.",
		"A phone taken off someone opens as theirs. Buy a new one at the bank or a hardware store for a new number.",
		"To start over, snap it: Contacts, Snap phone, Snap this phone, then tap again to confirm. It wipes the phone and leaves a fried phone with the old number.",
	]],
	["Vault at the bank", [
		"Your vault is your safe storage, kept at the bank.",
		"Talk to the clerk at the bank counter to open it.",
		"The bank refuses guns, ammo, drugs, contraband and unpaid goods.",
		"Pay that doesn't fit in your pockets, things from an ended lease and lost cases end up here.",
	]],
	["Duty at the bank", [
		"Police and EMS wages, and other duty pay, go into your bank, not your pockets.",
		"Bodycam fines for officers come out of the bank too.",
		"Deposit and take cash out at any working ATM; the Economy app shows your balance.",
	]],
	["Surrender", [
		"Tap the hands up key to put your hands up or down. With them up you can only walk, unarmed.",
		"Hold it to surrender: you stay in place and can't act until you hold it again.",
		"With your hands up, downed or cuffed you can be searched with your yes, robbed or arrested.",
	]],
	["Radio", [
		"Radios are issued to the police and EMS on duty; anyone else only has one if they took it.",
		"Press F2 to open your radio: pick what you hear, which channel you talk on, and the volume.",
		"Hold Caps Lock or Mouse 5 to talk on it. Hold V or Mouse 4 to talk to the people near you.",
	]],
	["Courier work", [
		"Couriers carry other players' cases to the bank. Everything for it is on your phone: Jobs, Courier.",
		"My cases lists your own cases: send one to your bank, report one stolen, or buy a new one.",
		"Hires shows bags waiting. Take one, collect it and hand it to the bank clerk: the fee, and a bonus from the city.",
		"Shop deliveries has goods for shops, the city's own among them when they run low. Every box goes to the buyer's shop.",
	]],
	["Grabbed", [
		"GRAB on the Z menu (INTERACT) takes hold of a player with hands up, surrendered or cuffed.",
		"The one holding walks; they can use you as a human shield, put you in a car or let go.",
		"Held? Mash the hands up key to struggle free once they're hurt or after a while.",
	]],
	["Gun shops", [
		"The legal gun shop is the street building the black market left. A gun from its dealer carries a serial in your name.",
		"A serial stays on the gun whoever holds it later, and police see your registered guns on your record.",
		"The black market dealer and Lenny are in the old market downstairs. Nothing they sell has a serial.",
	]],
	["Licences", [
		"Three weapon licences, bought at the bank: Pistol, then Shotgun, then Rifle.",
		"Anybody without a fresh felony can buy them, gang members too. A felony takes them all, and you wait some days before you can buy again.",
		"Nothing illegal needs a licence. It costs a lot of cash instead, from the dealer at the old market.",
		"The legal gun shops ask for the licence that covers what you buy.",
	]],
	["Lucky 14", [
		"The casino downstairs, by the gardener in the sewers. The other side of the city does business there.",
		"Only the Kastel network works down there. Other calls can't get through, and texts wait until you come back up.",
		"Police radios and phones are jammed downstairs.",
		"The cashiers keep a stash for what the bank refuses: guns, ammo, drugs and contraband.",
		"At the poker table you buy in with pocket cash. The roulette wheel takes each chip from your pocket.",
	]],
	["Reports and staff", [
		"Something broken, or someone breaking the rules? Use the REPORT tab, or type /report in chat.",
		"Say what you did, what you expected and what happened. Staff see where you were when you sent it.",
	]],
]

## The guide's pages: [title, the topics of GUIDE on it].
const GUIDE_PAGES := [
	["Start", ["First steps", "Jobs", "Phone", "Courier work", "Neighbours", "Taxi", "Reports and staff"]],
	["Home", ["Leases", "House keys", "Computers", "Network and internet", "Cars", "Clothes and health"]],
	["Money", ["Vault at the bank", "Duty at the bank", "Shops and bars", "Bills and loans", "Buying and selling", "Making things", "The Herald", "Licences", "Gun shops"]],
	["Law", ["Police", "EMS", "Radio", "Surrender", "Grabbed"]],
	["Street", ["Gangs", "Dark web", "Other work", "Lucky 14"]],
]

var hood
var net: Node
var tab := "me"
var _guide_at := "Start"
var _guide_drawn: Array = []   # the topics drawn on that page (for the self-test)
var _box: VBoxContainer
var _page: VBoxContainer
var _report_edit: LineEdit
var _stats := {}                # the last `stats` answer
var _debug_hint_shown := false
var _Stats: Script              # views/stats.gd, for its number format


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_main_menu", self)
	var stats_path := (get_script() as Script).resource_path.get_base_dir().path_join("stats.gd")
	if FileAccess.file_exists(stats_path):
		_Stats = load(stats_path)
	hood.ui.window(WINDOW, "HOOD RP", _build, {"width": 640, "on_open": _on_open, "on_close": _on_close})
	net.on("stats", func(data: Variant) -> void:
		if data is Dictionary and bool((data as Dictionary).get("ok", false)):
			_stats = data
			if _is_open() and tab == "me":
				_refresh())
	net.on("char_result", func(_d: Variant) -> void:
		if _is_open() and tab == "me":
			_refresh.call_deferred())   # views/id_card.gd stores the card first
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_stats = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_main_menu") and Engine.get_meta(&"hood_rp_main_menu") == self:
		Engine.remove_meta(&"hood_rp_main_menu")


# ------------------------------------------------------------------ for other views and the self-test

func open_tab(which: String) -> void:
	tab = which if _tab_known(which) else "me"
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


func is_open() -> bool:
	return _is_open()


# ------------------------------------------------------------------ keys

func _unhandled_input(event: InputEvent) -> void:
	if not net.active:
		return
	var menu_key := InputMap.has_action(ACTION) and event.is_action_pressed(ACTION)
	var report_key := InputMap.has_action(REPORT_ACTION) and event.is_action_pressed(REPORT_ACTION)
	if not menu_key and not report_key:
		return
	if menu_key and _debug_menu_wants(event):
		if not _debug_hint_shown:
			_debug_hint_shown = true
			hood.ui.toast(hood.t("Debug Tools are on, so %s opens the game's debug menu. The HOOD RP menu also opens with %s; move its key in CONTROLS.")
				% [_key_text("main_menu", "F5"), _key_text("report", "F8")], 0)
		return   # not handled: the game's debug menu takes it
	var want := "report" if report_key and not menu_key else ""
	if _is_open():
		if want == "" or tab == want:
			hood.ui.close(WINDOW)
		else:
			_show(want)
		get_viewport().set_input_as_handled()
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus() or _phone_typing():
		return
	get_viewport().set_input_as_handled()
	open_tab(want if want != "" else tab)


## The same press is the game's debug menu key and the game would open its debug window (Debug Tools on).
func _debug_menu_wants(event: InputEvent) -> bool:
	if not InputMap.has_action(GAME_DEBUG_ACTION) or not event.is_action_pressed(GAME_DEBUG_ACTION):
		return false
	return GameConfig != null and GameConfig.has_method(&"debug_tools_on") and bool(GameConfig.debug_tools_on())


func _phone_typing() -> bool:
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.typing())


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()
	if tab == "me":
		_ask_stats()


func _on_close(_w: Node) -> void:
	var binds := _binds()
	if binds != null and binds.has_method(&"cancel_capture"):
		binds.call(&"cancel_capture")
	_report_edit = null


func _show(which: String) -> void:
	var binds := _binds()
	if binds != null and binds.has_method(&"cancel_capture"):
		binds.call(&"cancel_capture")
	tab = which
	_refresh()
	if which == "me":
		_ask_stats()


func _ask_stats() -> void:
	if net.active and net.feature_on("statistics"):
		net.request("stats_get", {})


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_report_edit = null
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	for t: Array in TABS:
		var b := _text_button(hood.t(String(t[1])), _show.bind(String(t[0])))
		b.add_theme_color_override("font_color", UITheme.ACCENT_BRIGHT if tab == t[0] else UITheme.TEXT_MUTED)
		head.add_child(b)
	_box.add_child(head)
	_box.add_child(hood.ui.rule())
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 8)
	_box.add_child(_page)
	match tab:
		"controls":
			_controls_page()
		"guide":
			_guide_page()
		"report":
			_report_page()
		_:
			_me_page()
	_box.add_child(hood.ui.rule())
	var foot := HBoxContainer.new()
	var hint := _label(hood.t("Out of character. %s or Esc closes") % _key_text("main_menu", "F5"), UITheme.FONT_SM,
		UITheme.TEXT_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_child(hint)
	_box.add_child(foot)


# ------------------------------------------------------------------ ME

func _me_page() -> void:
	var card := _own_card()
	if card.is_empty():
		_page.add_child(_head("Character", hood.t("No character yet")))
	else:
		_page.add_child(_head("Character", "%s %s" % [String(card.get("first", "?")), String(card.get("last", "?"))]))
		if String(card.get("number", "")) != "":
			_page.add_child(_label(hood.t("ID card number: %s") % String(card["number"]), UITheme.FONT_SM, UITheme.TEXT_DIM))
	var id_view: Object = _meta(&"hood_rp_id_card")
	var short := String(id_view.get(&"_desc_short")) if id_view != null and id_view.get(&"_desc_short") != null else ""
	var sentence := String(id_view.get(&"_desc_text")) if id_view != null and id_view.get(&"_desc_text") != null else ""
	if net.feature_on("intros"):
		_page.add_child(_label(hood.t("HOW STRANGERS SEE YOU"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
		var desc := _label(sentence if sentence != "" else (short if short != "" else hood.t("No description yet.")),
			UITheme.FONT_MD, UITheme.TEXT)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(560, 0)
		_page.add_child(desc)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	if net.feature_on("intros"):
		buttons.add_child(_text_button(hood.t("EDIT DESCRIPTION"), func() -> void:
			hood.ui.close(WINDOW)
			hood.ui.open(DESCRIBE_WINDOW)))
	buttons.add_child(_text_button(hood.t("MY ID CARD (%s)") % _key_text("id_card", "F7"), func() -> void:
		hood.ui.close(WINDOW)
		var v: Object = _meta(&"hood_rp_id_card")
		if v != null and v.has_method(&"open_own"):
			v.call(&"open_own")))
	_page.add_child(buttons)
	_page.add_child(hood.ui.rule())
	_page.add_child(_label(hood.t("YOUR NUMBERS"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	if not net.feature_on("statistics"):
		_page.add_child(_label(hood.t("Statistics are off on this server."), UITheme.FONT_SM, UITheme.TEXT_DIM))
		return
	var values: Dictionary = _stats.get("values", {}) if _stats.get("values") is Dictionary else {}
	var units: Dictionary = _stats.get("units", {}) if _stats.get("units") is Dictionary else {}
	if values.is_empty():
		_page.add_child(_label(hood.t("Asking the server..."), UITheme.FONT_SM, UITheme.TEXT_DIM))
		return
	for s: Array in ME_STATS:
		var id := String(s[0])
		var row := HBoxContainer.new()
		var name_label := _label(hood.t(String(s[1])), UITheme.FONT_MD, UITheme.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(_label(_number(float(values.get(id, 0)), String(units.get(id, ""))), UITheme.FONT_MD,
			UITheme.ACCENT_BRIGHT, true))
		_page.add_child(row)
	var achievements: Array = _stats.get("achievements", []) if _stats.get("achievements") is Array else []
	if not achievements.is_empty():
		var earned := achievements.filter(func(a: Variant) -> bool: return a is Dictionary and bool(a.get("earned", false))).size()
		_page.add_child(_label(hood.t("Achievements earned: %d of %d") % [earned, achievements.size()], UITheme.FONT_SM,
			UITheme.TEXT_DIM))
	_page.add_child(_label(hood.t("Everything else is in the Services app on your phone."), UITheme.FONT_SM,
		UITheme.TEXT_MUTED))


func _number(value: float, unit: String) -> String:
	if _Stats != null:
		return String(_Stats.call(&"_format", value, unit))
	return str(roundi(value))


func _own_card() -> Dictionary:
	var v: Object = _meta(&"hood_rp_id_card")
	var mine: Variant = v.get(&"_mine") if v != null else null
	return mine if mine is Dictionary else {}


# ------------------------------------------------------------------ CONTROLS

func _controls_page() -> void:
	var intro := _label(hood.t("Every HOOD RP key and what it does. The function keys are shortcuts; this menu reaches the same screens. Interact is the game's F; KIT is on the Z menu."),
		UITheme.FONT_SM, UITheme.TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(560, 0)
	_page.add_child(intro)
	var hud: Object = _meta(&"hood_rp_voice_hud")   # views/voice_hud.gd: the mic test, nothing sent
	if hud != null and hud.has_method(&"mic_test_box"):
		_page.add_child(hud.call(&"mic_test_box"))
		_page.add_child(hood.ui.rule())
	var binds := _binds()
	if binds == null or not binds.has_method(&"build_keys"):
		_page.add_child(_label(hood.t("The keys list is not loaded."), UITheme.FONT_MD, UITheme.ERROR))
		return
	var keys := VBoxContainer.new()
	keys.add_theme_constant_override("separation", 6)
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll(420).add_child(keys)
	binds.call(&"build_keys", keys, ABOUT)


# ------------------------------------------------------------------ GUIDE

func _guide_page() -> void:
	var binds := _binds()
	if binds != null and binds.has_method(&"open_guide"):
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 16)
		top.add_child(_text_button(hood.t("KEY GUIDE"), func() -> void: binds.call(&"open_guide")))
		var note := _label(hood.t("Every key on one page, for new players."), UITheme.FONT_SM, UITheme.TEXT_DIM)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(note)
		_page.add_child(top)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 18)
	var shown: Array = []
	for one: Array in GUIDE_PAGES:
		var title := String(one[0])
		var b := _text_button(hood.t(title), func() -> void:
			_guide_at = title
			_refresh())
		b.add_theme_color_override("font_color", UITheme.ACCENT_BRIGHT if _guide_at == title else UITheme.TEXT_MUTED)
		pages.add_child(b)
		if _guide_at == title:
			shown = one[1]
	_page.add_child(pages)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll(390).add_child(list)
	_guide_drawn = []
	for entry: Array in GUIDE:
		if not shown.has(entry[0]):
			continue
		_guide_drawn.append(String(entry[0]))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.add_child(_label(hood.t(String(entry[0])).to_upper(), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true))
		for line: String in entry[1]:
			var l := _label(hood.t(line), UITheme.FONT_SM, UITheme.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(540, 0)
			v.add_child(l)
		list.add_child(v)


## Opens one page of the guide and answers the topics drawn on it (for the self-test).
func guide_show(page: String) -> Array:
	_guide_at = page
	_show("guide")
	return _guide_drawn.duplicate()


## The guide's topic titles, in order (for the self-test).
func guide_titles() -> Array:
	var out: Array = []
	for entry: Array in GUIDE:
		out.append(String(entry[0]))
	return out


# ------------------------------------------------------------------ REPORT

func _report_page() -> void:
	var text := _label(hood.t("Tell the staff about a problem: what you did, what you expected, what happened. They see where you were when you sent it. One line; to add more to your last report, type /reportcontinue and your text in chat. /report in chat does the same."),
		UITheme.FONT_MD, UITheme.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(560, 0)
	_page.add_child(text)
	_report_edit = LineEdit.new()
	_report_edit.max_length = REPORT_MAX
	_report_edit.placeholder_text = hood.t("pressed F at my door, expected it to open, it said Locked")
	_report_edit.custom_minimum_size = Vector2(560, 0)
	_report_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_report_edit.text_submitted.connect(func(_t: String) -> void: _send_report())
	_page.add_child(_report_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_text_button(hood.t("SEND"), _send_report))
	var also := _label(hood.t("Shortcut: %s") % _key_text("report", "F8"), UITheme.FONT_SM, UITheme.TEXT_MUTED)
	also.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(also)
	_page.add_child(row)
	_report_edit.grab_focus.call_deferred()


func _send_report() -> void:
	if not is_instance_valid(_report_edit):
		return
	var body := _report_edit.text.strip_edges()
	if body == "":
		hood.ui.toast(hood.t("Write what happened first."), 2)
		return
	if UIManager == null or not UIManager.has_method(&"submit_player_chat"):
		hood.ui.toast(hood.t("Type /report in chat instead."), 2)
		return
	UIManager.submit_player_chat("/report " + body.left(REPORT_MAX))   # the server answers with a toast
	hood.log_info("main menu: report sent (%d characters)" % body.length(), MOD)
	_report_edit.text = ""


# ------------------------------------------------------------------ pieces (the game's own)

func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW) if UIManager != null else null
	return w != null and w.is_open


func _tab_known(which: String) -> bool:
	for t: Array in TABS:
		if t[0] == which:
			return true
	return false


func _binds() -> Object:
	return _meta(&"hood_rp_binds")


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v if v is Object and is_instance_valid(v) else null


func _key_text(id: String, fallback: String) -> String:
	var binds := _binds()
	return String(binds.call(&"key_text", id)) if binds != null and binds.has_method(&"key_text") else fallback


func _scroll(height: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(scroll)
	return scroll


## Caption over a line, like the admin window's head.
func _head(caption: String, line: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(_label(hood.t(caption).to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var l := _label(line, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return v


## The game's text button (UITheme.apply_text_button).
func _text_button(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
