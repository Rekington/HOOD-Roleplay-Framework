extends Node
## The phone's app layout on HOOD RP servers (asked 2026-12-07), and three apps of our own:
##   Jobs, Economy, Services / Contacts, Map, Vehicles / Dark web, Leases, Coming soon (three rows of three).
## - Economy (views/bank_app.gd) takes the vanilla Bank icon's place: Bank is hidden while RP is on. It holds the bank,
##   the vault and the Market.
## - Dark web and Services (id STATS: it was the Statistics app until v0.2.104) are placeholders that say what they
##   will be (CYCLES.md, "Phone apps for RP"). Services takes the place of Quests, which is hidden while RP is on (the story is skipped on RP servers).
## - Coming soon lists what's still to come in HOOD RP (views/roadmap.gd), on the phone kit: categories, then one
##   category's entries with how far each is, then an entry's page. Back goes one screen back. soon_page() says which
##   screen shows ("" the categories, "<group>", "<group>/<title>"); open_soon(group, title) opens one.
## - Vehicles (views/vehicles.gd) takes the vanilla Taxi icon's place: the Taxi app is gone. Its driver rows are on
##   the Taxi job's page in Jobs, asking for a lift is in Services (views/taxi_app.gd draws both), and the game's Taxi
##   icon is hidden while RP is on. The slot was Territory's from 2026-12-11; since J3 (2026-12-14) Territory is a
##   Coming soon row in Contacts, Your Gang (views/contacts.gd), and Vehicles is no longer inside Leases.
## Off RP servers our apps are hidden and Quests and Taxi are back, so single player looks like vanilla.
##
## For the other RP systems (2026-12-07):
## - A real Dark web or Services app registers itself with `hood.phone.add_app` under the same id (DARKWEB,
##   STATS); the placeholder here is only added if nothing else took the id by the end of loading.
## - Contacts takes Messages' place: vanilla Messages is hidden while RP is on. Texts and Police open from Contacts,
##   Records from Police (NESTED), so the phone keeps nine icons. Careers is a section inside Services (views/stats.gd),
##   not an app, since v0.2.104.
## - Police on duty: `Engine.get_meta(&"hood_rp_phone").restrict(["jobs", ...], "police", "Off duty only.")` keeps
##   every icon on the grid but greys out and locks the ones not listed: a tap only shows the reason (v0.2.105, they
##   were hidden before). `restrict([], "police")` gives the full phone back. `set_hidden(id, true)` hides one app
##   (Records).
## - `put_in_slot(POLICE, DARKWEB, "police")` shows a nested app's icon in the place of another app, which hides
##   (officers: Police where citizens have the Dark web, so the grid keeps nine icons). Back from it goes home.
## - `set_look("police", true)` draws the police look on the home screen: a navy header with a red and blue light bar
##   above the icons (plain Controls in the phone's own font, no art files). `set_look("kastel", true)` (G1,
##   2026-12-11, views/darkweb.gd downstairs at the Lucky 14) draws the criminal look the same way: a near black red
##   header with a red and darker red bar, KASTEL NETWORK. One look at a time; the police look is never asked for on a
##   phone that is downstairs as KASTEL (a police phone has no KASTEL Network app).
## - `set_app_label(id, label)` renames an app's icon while it shows (the Dark web is "KASTEL Network" downstairs).
## - Contacts, Texts, Police and Records show only while their feature is on (FEATURE_OF).
## - A police phone (asked 2026-12-11: "it just looks like a civ phone without any of the illegal gubbins", on duty
##   and off): views/police.gd calls `set_police_phone(true)` for anyone in the force. The illegal apps (ILLEGAL_APPS,
##   the Dark web) are gone from the grid, not greyed, and the Police app sits in the Dark web's slot so the grid keeps
##   nine icons. Other views ask `police_phone()` and listen to `police_phone_changed` to drop their illegal rows
##   (Contacts: KASTEL Network and Your Gang; Coming soon: roadmap.gd `for_police`;
##   Services: crime numbers; Market: Black Market hints).
##
## Game and loader pieces used: the loader's phone kit (api/phone.gd `add_app`, `on_built`), PhoneWindow `APPS`
## (the order the grid is drawn in), its `_apps_box` (icons named "App_<id>") and `_app_buttons` (pad order).
## Icon ids: a grid rebuilt while the old icons are still in the tree (only queued for deletion) gives the new icons
## generated names, so the id is read from the icon's pressed connection (`_on_app_pressed.bind(id)`, see _icon_id)
## and the icon is renamed back to "App_<id>" once the old ones are gone (_rename_icons).

signal police_phone_changed(on: bool)

const MOD := "hood_rp"
const JOBS := "jobs"   # the game's own app, drawn by views/jobs_levels.gd on RP
const DARKWEB := "hood_rp_darkweb"
const STATS := "hood_rp_stats"
const SOON := "hood_rp_soon"
const CONTACTS := "hood_rp_contacts"
const TEXTS := "hood_rp_texts"
const POLICE := "hood_rp_police"
const RECORDS := "hood_rp_records"
const VEHICLES := "hood_rp_vehicles"
const ECONOMY := "hood_rp_economy"
## Our apps, shown only while RP is on.
const RP_APPS := [ECONOMY, DARKWEB, STATS, SOON, VEHICLES, CONTACTS, TEXTS, POLICE, RECORDS,
	"hood_rp_leases"]
## Apps that live inside another app (design 2026-12-07: nine icons on the phone). Their icon never shows; the parent
## has a row that opens them, and Back returns to the parent.
const NESTED := {TEXTS: CONTACTS, POLICE: CONTACTS, RECORDS: POLICE}
## Apps shown only while their feature switch is on (net.feature_on). Dark web, Services, Contacts and Vehicles show
## either way (a grid icon, so the phone keeps nine): each says what is off inside.
const FEATURE_OF := {TEXTS: "messages", POLICE: "police", RECORDS: "careers"}
## Apps a police phone never shows (set_police_phone): gone, not greyed.
const ILLEGAL_APPS := [DARKWEB]
## The owner name a police phone's slot is kept under (put_in_slot).
const POLICE_PHONE_SLOT := "police_phone"
## Vanilla apps hidden while RP is on.
## Messages lives in Contacts on RP, Bank in Economy, Taxi in Jobs (driving) and Services (a lift).
const HIDDEN_ON_RP := ["quests", "messages", "bank", "taxi"]
## App ids never shown (an old Taxi or Territory page, if a stale copy of a view still registers it).
const NEVER_SHOWN := ["hood_rp_taxi", "hood_rp_territory"]
## Meta on each grid icon: the app id it opens (read once from its pressed connection).
const ID_META := &"hood_rp_app_id"
## Frames to wait for the old icons to be freed before giving up on renaming (no endless retries).
const RENAME_TRIES := 5
## A locked icon (restrict): greyed out, and a layer on top that takes the tap and says why.
const LOCK_MODULATE := Color(0.42, 0.42, 0.42, 0.75)
const LOCK_LAYER := "HoodRpLocked"
const LOCK_META := &"hood_rp_locked"
## The police look (set_look): the header above the icons.
const LOOK_HEADER := "HoodRpLookHeader"
const POLICE_NAVY := Color(0.06, 0.10, 0.22, 0.96)
const POLICE_RED := Color(0.86, 0.20, 0.22)
const POLICE_BLUE := Color(0.22, 0.45, 0.95)
## The KASTEL look (set_look "kastel"): criminal red with a darker red accent. views/darkweb.gd uses the same three.
const KASTEL_DARK := Color(0.16, 0.03, 0.04, 0.96)
const KASTEL_RED := Color(0.86, 0.12, 0.14)
const KASTEL_DEEP := Color(0.45, 0.04, 0.07)
const LOOKS := {
	"police": {"bg": POLICE_NAVY, "border": POLICE_BLUE, "bar": [POLICE_RED, POLICE_BLUE],
		"title": "POLICE DEPARTMENT", "sub": "On duty. Other apps open off duty."},
	"kastel": {"bg": KASTEL_DARK, "border": KASTEL_RED, "bar": [KASTEL_RED, KASTEL_DEEP],
		"title": "KASTEL NETWORK", "sub": "Downstairs at the Lucky 14. The Kastel run this line."},
}
## The grid order. Ids not listed (other mods' apps) keep their place after these.
const ORDER := ["jobs", "bank", ECONOMY, STATS, "quests", "messages", CONTACTS, TEXTS, "map", VEHICLES, "taxi",
	DARKWEB,
	"hood_rp_leases",
	RECORDS, POLICE, SOON]

## State colours, the phone apps' own palette (as in the Leases app). Playable is the same green, lightened.
const CHIP_COMPLETE := Color(0.36, 0.86, 0.46)
const CHIP_PLAYABLE := Color(0.64, 0.94, 0.68)
const CHIP_TESTING := Color(0.98, 0.80, 0.16)
const CHIP_IN_DEVELOPMENT := Color(0.86, 0.33, 0.30)
const CHIP_LATER := Color(0.66, 0.66, 0.62)
## The five roadmap states (views/roadmap.gd): name, colour, and what it means (under the state on an entry's page).
## The bot says the same in #coming-soon (comingsoon.py STATES).
const STATES := {
	"complete": {"text": "Complete", "color": CHIP_COMPLETE, "what": "Live; the rest only adds to it."},
	"playable": {"text": "Playable", "color": CHIP_PLAYABLE, "what": "Live in the city now."},
	"testing": {"text": "Being checked", "color": CHIP_TESTING, "what": "Built, being checked before it is switched on."},
	"in_development": {"text": "In development", "color": CHIP_IN_DEVELOPMENT, "what": "Being built."},
	"later": {"text": "Later", "color": CHIP_LATER, "what": "Planned, not built yet."},
}
var hood
var net: Node
var _Row: GDScript
var _phones: Array = []   # built PhoneWindows
var _Roadmap: GDScript
var _soon_pages: Array[Dictionary] = []   # {head, list} per built phone
var _soon_group := ""                     # the Coming soon category shown, "" = the categories
var _soon_title := ""                     # the entry shown (its title in roadmap.gd SOON), "" = the category's list
var _allowed: Array = []                  # app ids allowed while restricted (police on duty); [] = all
var _restricts := {}                      # owner -> allowed ids; _allowed is what they all allow
var _lock_reasons := {}                   # owner -> what a tap on an icon it locks says
var _slots := {}                          # owner -> [app shown, app whose place it takes] (put_in_slot)
var _look := ""                           # "" or "police": the home screen's look (set_look)
var _police_phone := false                # set_police_phone: no illegal apps or rows on this phone
var _messages_buttons := {}               # phone instance id -> vanilla Messages button held while RP is on
var _hidden := {}                         # app id -> true: hidden by its own view (Records for non-police)
var _came_from: Array[Dictionary] = []    # {from, to, restore, first}, newest last: see open_from
var _reapply := {}                        # phone instance id -> true: an _apply is queued after the grid changed
var _arranging := false                   # _apply is moving icons: the order changes that causes are our own
var _rename_pending := {}                 # phone instance id -> true: a rename retry waits for the next frame
var _rename_tries := {}                   # phone instance id -> retries in a row that were still blocked
var _labels := {}                         # app id -> the label set_app_label gave it (shown on hover)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	var here := (get_script() as Script).resource_path.get_base_dir()
	_Row = load(here.path_join("phone_row.gd"))
	_Roadmap = load(here.path_join("roadmap.gd"))
	Engine.set_meta(&"hood_rp_phone", self)
	# after every view has loaded, so a real Dark web or Services app wins over its placeholder
	_add_placeholders.call_deferred()
	_add_to_search.call_deferred()   # the search loads after this view
	hood.phone.add_app({"id": SOON, "label": "Coming soon", "glyph": &"news", "build": _build_soon,
		"on_open": func(_page, _phone) -> void: open_soon(),
		"on_back": func(_page, _phone) -> bool:
			if _soon_group == "":
				return false
			open_soon(_soon_group if _soon_title != "" else "")
			return true,
	}, MOD)
	hood.phone.on_built(_on_phone_built)
	net.active_changed.connect(func(_on: bool) -> void:
		_came_from.clear()
		set_app_label(JOBS, "Jobs and Skills" if _on else "Jobs")
		_apply_all())
	net.shared_changed.connect(func(key: String, _value) -> void:
		if key == "features":
			_apply_all())


# ------------------------------------------------------------------ layout

func _add_placeholders() -> void:
	if not hood.phone.apps.has(DARKWEB):
		_add_placeholder(DARKWEB, "Dark web", &"globe", "DARK WEB",
			"Illegal work moves here from Jobs, sorted by category: theft, drugs, heists, and buyers for what you take.")
	if not hood.phone.apps.has(STATS):
		_add_placeholder(STATS, "Services", &"rank", "SERVICES",
			"Police help, careers, courier hires, and your character in numbers with achievements.")
	_sort_app_list()
	_nest_back_buttons()
	_apply_all()


## Back from a nested app: the app's own steps back, then the app the player came from (open_from), then its parent
## app, never the home screen. An entry pushed with `first` is taken before the app's own steps.
func _nest_back_buttons() -> void:
	for id: String in NESTED:
		if not hood.phone.apps.has(id):
			continue
		var def: Dictionary = hood.phone.apps[id]
		var own: Callable = def.get("on_back", Callable())
		var parent: String = NESTED[id]
		var app: String = id
		def["on_back"] = func(page, phone) -> bool:
			if _came_from_first(app) and _back_to_came_from(phone, app):
				return true
			if own.is_valid() and bool(own.call(page, phone)):
				return true
			if _back_to_came_from(phone, app):
				return true
			if _slot_of(app) != "":
				return false   # opened from its own icon (put_in_slot): Back goes home like any app
			open_app(phone, parent)
			return true
		# The game's built-in loader (0.14.38) copied on_back into PhoneWindow.mod_apps when the app was added and
		# reads that copy; the community loader reads ours. Set both.
		var mod_apps: Variant = (PhoneWindow as Script).get(&"mod_apps")
		if mod_apps is Dictionary and (mod_apps as Dictionary).has(id):
			((mod_apps as Dictionary)[id] as Dictionary)["on_back"] = def["on_back"]


## Open an app page (nested or not) on this phone, as if its icon was pressed. A game app (Jobs) is opened by
## pressing its own icon, so the game and the loader do what a tap does.
func open_app(phone, id: String) -> void:
	if police_phone() and ILLEGAL_APPS.has(id):
		return   # a police phone has no Dark web: nothing leads there
	var locked := lock_reason(id)
	if locked != "":
		tap_locked(locked)   # another app's button leads to a locked app (police on duty): the same answer as its icon
		return
	if not hood.phone.apps.has(id) and _press_icon(phone, id):
		return
	if phone != null and hood.phone.has_method(&"_app_pressed") and hood.phone._app_pressed(phone, StringName(id)):
		return   # community loader
	if phone != null and is_instance_valid(phone) and phone.has_method(&"show_page"):
		phone.show_page(StringName(id))   # built-in loader: opens on this phone, keeps the inventory open
		return
	hood.phone.open(id)


func _press_icon(phone, id: String) -> bool:
	var icon: Node = icon_of(phone, id)
	if icon == null:
		return false
	var button: BaseButton = icon as BaseButton
	if button == null:
		var found: Array[Node] = icon.find_children("*", "BaseButton", true, false)
		if found.is_empty():
			return false
		button = found[0] as BaseButton
	button.pressed.emit()
	return true


## The live icon (not one queued for deletion) on this phone's grid that opens app `id`, or null. By id, not by name:
## right after a rebuild the new icons can still carry generated names.
func icon_of(phone, id: String) -> Node:
	if phone == null or not is_instance_valid(phone):
		return null
	var grid: Variant = phone.get(&"_apps_box")
	if not grid is Node:
		return null
	for child: Node in (grid as Node).get_children():
		if not child.is_queued_for_deletion() and _icon_id(child) == id:
			return child
	return null


## The app id a grid icon opens. The game binds it to the icon's pressed signal (PhoneWindow._make_app_icon:
## `_on_app_pressed.bind(id)`), which survives any renaming; cached as meta. Falls back to the "App_<id>" name (a game
## or loader that builds icons another way). A generated name without that connection is returned as is, uncached.
func _icon_id(icon: Node) -> String:
	if icon.has_meta(ID_META):
		return String(icon.get_meta(ID_META))
	var id := ""
	if icon is BaseButton:
		for conn: Dictionary in (icon as BaseButton).pressed.get_connections():
			var cb: Callable = conn["callable"]
			if cb.get_method() != &"_on_app_pressed":
				continue
			var bound: Array = cb.get_bound_arguments()
			if bound.size() == 1:
				id = String(bound[0])
				break
	if id == "":
		var node_name := String(icon.name)
		if not node_name.begins_with("App_"):
			return node_name
		id = node_name.trim_prefix("App_")
	icon.set_meta(ID_META, id)
	return id


# ------------------------------------------------------------------ came-from stack

## One app opens another app's screen (Jobs -> Careers, Contacts -> Texts, Police -> Records ...): remember where the
## player came from, then open `to_app`. Back there returns to `from_app` once `to_app`'s own steps are done.
## `restore` (called after `from_app` opens again, as its on_open resets it) puts it back on the screen the player
## left. `first`: Back returns straight to `from_app`, before `to_app`'s own steps (a page opened deep, such as one
## conversation in Texts).
## Phone only: no server traffic, nothing per frame. The stack is cleared when the phone closes or RP turns off.
func open_from(phone, from_app: String, to_app: String, restore := Callable(), first := false) -> void:
	came_from(from_app, to_app, restore, first)
	open_app(phone, to_app)


## The same, for openers that open the page themselves (views/texts.gd open_inbox / open_thread): call it first.
func came_from(from_app: String, to_app: String, restore := Callable(), first := false) -> void:
	if from_app == to_app:
		return
	if not _came_from.is_empty() and String((_came_from.back() as Dictionary)["to"]) != from_app:
		_came_from.clear()   # the player left that chain another way: what it held is stale
	_came_from.append({"from": from_app, "to": to_app, "restore": restore, "first": first})


func clear_came_from() -> void:
	_came_from.clear()


func _came_from_first(app: String) -> bool:
	if _came_from.is_empty():
		return false
	var top: Dictionary = _came_from.back()
	return String(top["to"]) == app and bool(top["first"])


## Back in `app`: go back to the app the player came from. False when nothing (or something stale) is there.
func _back_to_came_from(phone, app: String) -> bool:
	if _came_from.is_empty():
		return false
	var top: Dictionary = _came_from.back()
	if String(top["to"]) != app:
		_came_from.clear()   # opened another way (its icon, the police check): the stack is stale
		return false
	_came_from.pop_back()
	open_app(phone, String(top["from"]))
	var restore: Callable = top["restore"]
	if restore.is_valid():
		restore.call_deferred()   # after the app's on_open, which puts it on its first screen
	return true


## The phone window closed: forget the stack. Connected to whatever the window has (visibility_changed, and a
## closed signal without arguments when the game's JuicyWindow has one).
func _watch_close(phone) -> void:
	if phone is CanvasItem:
		(phone as CanvasItem).visibility_changed.connect(func() -> void:
			if is_instance_valid(phone) and not (phone as CanvasItem).is_visible_in_tree():
				_came_from.clear())
	if phone is Object:
		for info: Dictionary in (phone as Object).get_signal_list():
			var sig := String(info.get("name", ""))
			var args: Variant = info.get("args")
			if (sig == "closed" or sig == "window_closed") and args is Array and (args as Array).is_empty():
				(phone as Object).connect(StringName(sig), clear_came_from)


## The game re-shows Messages each time the phone opens once weed deals are unlocked (phone_window.gd
## `_sync_locked_apps` sets `_messages_button.visible`). On RP, Contacts replaces it, so we take the button out of
## that function's reach (it returns early on null) and give it back off RP.
func _hold_messages_button(phone) -> void:
	var key: int = phone.get_instance_id()
	var button: Variant = phone.get(&"_messages_button")
	if net.active:
		if button != null:
			_messages_buttons[key] = button
			phone.set(&"_messages_button", null)
	elif button == null and _messages_buttons.has(key) and is_instance_valid(_messages_buttons[key]):
		phone.set(&"_messages_button", _messages_buttons[key])
		_messages_buttons.erase(key)


## Is this app there for the player right now (registered, RP on, its feature on)? For parent apps' rows.
func app_ready(id: String) -> bool:
	return _app_on(id)


## Can the player open this app right now, from its icon or from its parent app? Quick search lists these only
## (views/phone_search.gd): never an icon that is hidden or locked, never an illegal app on a police phone.
func can_open(phone, id: String) -> bool:
	if not net.active or NEVER_SHOWN.has(id) or _hidden.has(id) or lock_reason(id) != "":
		return false
	if police_phone() and ILLEGAL_APPS.has(id):
		return false
	if RP_APPS.has(id):
		return _app_on(id)
	var icon := icon_of(phone, id) as CanvasItem
	return icon != null and icon.visible


## Police on duty and similar: only these app ids open while RP is on; every other icon stays on the grid, greyed
## out and locked, and a tap on it shows `reason` (the first owner's that locks it). [] gives the whole phone back.
## Each `owner` keeps its own list, so two systems can't undo each other; an id opens only if every list allows it.
func restrict(allowed: Array, owner := "", reason := "") -> void:
	if allowed.is_empty():
		_restricts.erase(owner)
		_lock_reasons.erase(owner)
	else:
		_restricts[owner] = allowed.duplicate()
		_lock_reasons[owner] = reason
	_allowed = []
	var first := true
	for ids: Array in _restricts.values():
		_allowed = ids.duplicate() if first else _allowed.filter(func(id) -> bool: return ids.has(id))
		first = false
	if not first and _allowed.is_empty():
		_allowed = ["jobs"]   # lists that share nothing: keep the phone usable rather than show everything
	_apply_all()


## Show nested app `id`'s icon in the place of app `replaces` (which hides), for this owner; `id` "" takes it back.
## Officers on duty: put_in_slot(POLICE, DARKWEB, "police"). Back from `id` opened there goes home, not to its parent.
func put_in_slot(id: String, replaces: String, owner := "") -> void:
	var want: Array = [] if id == "" else [id, replaces]
	if _slots.get(owner, []) == want:
		return
	if want.is_empty():
		_slots.erase(owner)
	else:
		_slots[owner] = want
	_apply_all()


## The app whose place `id` takes now ("" when it has no slot of its own).
func _slot_of(id: String) -> String:
	for pair: Array in _slots.values():
		if String(pair[0]) == id:
			return String(pair[1])
	return ""


func _replaced(id: String) -> bool:
	for pair: Array in _slots.values():
		if String(pair[1]) == id:
			return true
	return false


## The home screen's look: "police" (a navy header with a light bar above the icons), "kastel" (the same in red) or
## "" (the game's own).
func set_look(which: String, on: bool) -> void:
	var want := which if on else ("" if _look == which else _look)
	if want == _look:
		return
	_look = want
	_apply_all()


func look() -> String:
	return _look


## A police phone (anyone in the force, on duty or off): the illegal apps leave the grid and the Police app takes the
## Dark web's slot (the grid keeps nine icons). Other views drop their illegal rows (police_phone_changed).
func set_police_phone(on: bool) -> void:
	if on == _police_phone:
		return
	_police_phone = on
	if on:
		_slots[POLICE_PHONE_SLOT] = [POLICE, DARKWEB]
	else:
		_slots.erase(POLICE_PHONE_SLOT)
	_apply_all()
	open_soon()   # the Coming soon categories, with or without the illegal entries
	police_phone_changed.emit(on)


## Rename an app's icon. The game shows an icon's name only in the phone's bottom label (AppName) while the pointer is
## over it, with the label the icon was built with held in its hover handlers (PhoneWindow._make_app_icon), and the
## icon itself has no text. So the label goes three places: the app list (PhoneWindow.APPS, so a rebuilt grid builds it
## with the new one), the icon's "label" meta, and hover handlers of our own on every built icon that run after the
## game's and put the new name in the bottom label (and take it out again). A label showing now is changed at once.
func set_app_label(id: String, label: String) -> void:
	var old := ""
	for app: Dictionary in hood.phone.app_list():
		if String(app.get("id", "")) == id:
			old = String(app.get("label", ""))
			if old != label and not hood.phone.app_list().is_read_only():
				app["label"] = label
	if old == "" and not _labels.has(id):
		return   # no such app
	var was := String(_labels.get(id, old))
	_labels[id] = label
	_phones = _phones.filter(func(p) -> bool: return is_instance_valid(p))
	for phone in _phones:
		var icon: Node = icon_of(phone, id)
		if icon != null:
			_hook_label(phone, icon, id)
		var shown: Variant = phone.get(&"_app_name")
		if shown is Label and was != "" and [was.to_upper(), old.to_upper()].has((shown as Label).text):
			_show_label(shown as Label, label)


## The label an app's icon shows on hover now (set_app_label's, or the one the game built it with).
func app_label(phone, id: String) -> String:
	var icon: Node = icon_of(phone, id)
	if icon == null:
		return ""
	return String(icon.get_meta(&"label", ""))


## Put our hover handlers on an icon that has a label of ours (once per icon; a rebuilt icon is a new node).
func _hook_label(phone, icon: Node, id: String) -> void:
	if not _labels.has(id) or not icon is Control:
		return
	icon.set_meta(&"label", String(_labels[id]))
	if icon.has_meta(&"hood_rp_label_hook"):
		return
	icon.set_meta(&"hood_rp_label_hook", true)
	(icon as Control).mouse_entered.connect(_label_entered.bind(phone, id))
	(icon as Control).mouse_exited.connect(_label_exited.bind(phone, id))


func _label_entered(phone, id: String) -> void:
	var shown: Variant = phone.get(&"_app_name") if is_instance_valid(phone) else null
	if shown is Label and _labels.has(id):
		_show_label(shown as Label, String(_labels[id]))


func _label_exited(phone, id: String) -> void:
	var shown: Variant = phone.get(&"_app_name") if is_instance_valid(phone) else null
	if shown is Label and _labels.has(id) and (shown as Label).text == String(_labels[id]).to_upper():
		_show_label(shown as Label, "")


## The bottom label as the game sets it: the name upper case and fitted, or the idle "APPS" ("" = idle).
func _show_label(shown: Label, label: String) -> void:
	shown.text = label.to_upper() if label != "" else String(PhoneWindow.MENU_IDLE)
	var theme: Variant = UITheme   # the game fits the name as it sets it (PhoneWindow: UITheme.fit_text)
	if theme is GDScript:
		for m: Dictionary in (theme as GDScript).get_script_method_list():
			if String(m.get("name", "")) == "fit_text":
				(theme as GDScript).call(&"fit_text", shown, PhoneWindow.FIT_MIN_SCALE)
				return
	elif theme is Object and (theme as Object).has_method(&"fit_text"):
		(theme as Object).call(&"fit_text", shown, PhoneWindow.FIT_MIN_SCALE)


## True while this is a police phone (set_police_phone). Views hide illegal rows while it is.
func police_phone() -> bool:
	return _police_phone and net != null and net.active


## Why a tap on this icon is refused now ("" = it opens).
func lock_reason(id: String) -> String:
	if not net.active or _allowed.is_empty() or _allowed.has(id):
		return ""
	for who: String in _restricts:
		if not (_restricts[who] as Array).has(id):
			var why := String(_lock_reasons.get(who, ""))
			return why if why != "" else hood.t("Locked.")
	return hood.t("Locked.")


## A view hides its own app for this player (Records for anyone not in the police). The layout keeps it hidden.
func set_hidden(id: String, hidden: bool) -> void:
	if bool(_hidden.get(id, false)) == hidden:
		return
	if hidden:
		_hidden[id] = true
	else:
		_hidden.erase(id)
	_apply_all()


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_phone") and Engine.get_meta(&"hood_rp_phone") == self:
		Engine.remove_meta(&"hood_rp_phone")

## PhoneWindow.APPS is the order the grid is drawn in: sort it once, after our apps are in.
func _sort_app_list() -> void:
	var list: Array[Dictionary] = hood.phone.app_list()
	if list.is_read_only():
		return
	var sorted := list.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(String(a["id"])) < _rank(String(b["id"])))
	list.clear()
	list.append_array(sorted)


func _rank(id: String) -> int:
	var slot := _slot_of(id)
	var i := ORDER.find(slot if slot != "" else id)
	return i if i >= 0 else ORDER.size()


func _on_phone_built(phone, _root: Control) -> void:
	if not _phones.has(phone):
		_phones.append(phone)
		_watch_close(phone)
		# The game rebuilds the icons when any mod adds or removes an app later (PhoneWindow.rebuild_app_grid), in the
		# raw list order and all shown: lay them out again after that.
		var grid: Variant = phone.get(&"_apps_box")
		if grid is Node:
			(grid as Node).child_order_changed.connect(_queue_apply.bind(phone))
	_apply(phone)


func _queue_apply(phone) -> void:
	if _arranging:
		return   # our own moves in _apply, not a rebuild by the game
	var key := (phone as Object).get_instance_id()
	if _reapply.has(key):
		return
	_reapply[key] = true
	(func() -> void:
		_reapply.erase(key)
		if is_instance_valid(phone):
			_apply(phone)).call_deferred()


func _apply_all() -> void:
	_phones = _phones.filter(func(p) -> bool: return is_instance_valid(p))
	for phone in _phones:
		_apply(phone)


## Order the icons (other mods may have added theirs after the list was sorted) and show or hide by RP state.
func _apply(phone) -> void:
	var grid: Node = phone.get(&"_apps_box")
	if grid == null:
		return
	var icons: Array = grid.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	var ids := {}   # icon -> app id
	for icon: Node in icons:
		ids[icon] = _icon_id(icon)
	icons.sort_custom(func(a: Node, b: Node) -> bool:
		return _rank(String(ids[a])) < _rank(String(ids[b])))
	_arranging = true
	for i in icons.size():
		if icons[i].get_index() != i:
			grid.move_child(icons[i], i)
	_arranging = false
	var buttons: Variant = phone.get(&"_app_buttons")
	if buttons is Array:
		(buttons as Array).sort_custom(func(a, b) -> bool:
			return (a as Node).get_index() < (b as Node).get_index() if is_instance_valid(a) and is_instance_valid(b) else false)
	var hidden: Array = HIDDEN_ON_RP.duplicate()
	_hold_messages_button(phone)
	for icon: Node in icons:
		if not icon is CanvasItem:
			continue
		var id := String(ids[icon])
		var show := true
		if RP_APPS.has(id):
			show = net.active and (not FEATURE_OF.has(id) or net.feature_on(FEATURE_OF[id]))
			if NESTED.has(id):
				show = show and _slot_of(id) != ""   # opened from its parent app, unless it has a slot of its own
		elif hidden.has(id):
			show = not net.active
			if id == "bank" and not hood.phone.apps.has(ECONOMY):
				show = true   # no Economy app (a loader that can't take apps): keep the Bank icon
		if _hidden.has(id):
			show = false
		if net.active and _replaced(id):
			show = false   # another app sits in its place (put_in_slot)
		if NEVER_SHOWN.has(id):
			show = false
		if police_phone() and ILLEGAL_APPS.has(id):
			show = false   # a police phone: gone, not greyed
		(icon as CanvasItem).visible = show
		_set_locked(icon as CanvasItem, lock_reason(id) if show else "")
		_hook_label(phone, icon, id)
	_draw_look(phone, grid)
	_rename_icons(phone, grid, icons, ids)
	_log_layout(phone, grid, icons, ids)


## Give each icon its "App_<id>" name back (the game's pad focus and the views find icons by it). A name still held
## by an old icon that is only queued for deletion is freed at the end of the frame: try again next frame, at most
## RENAME_TRIES frames in a row. Renaming changes no child order, so it never wakes _queue_apply; _arranging guards
## it anyway.
func _rename_icons(phone, grid: Node, icons: Array, ids: Dictionary) -> void:
	var blocked := false
	_arranging = true
	for icon: Node in icons:
		var want := "App_" + String(ids[icon])
		if String(icon.name) == want or want.validate_node_name() != want:
			continue
		var other: Node = grid.get_node_or_null(NodePath(want))
		if other != null and other != icon:
			if other.is_queued_for_deletion():
				blocked = true
			continue   # else a live icon already has it (the same app twice): leave both
		icon.name = want
	_arranging = false
	var key := (phone as Object).get_instance_id()
	if not blocked:
		_rename_tries.erase(key)
		return
	if _rename_pending.has(key) or not is_inside_tree():
		return
	var tries: int = _rename_tries.get(key, 0)
	if tries >= RENAME_TRIES:
		return
	_rename_tries[key] = tries + 1
	_rename_pending[key] = true
	get_tree().process_frame.connect(_rename_retry.bind(phone, key), CONNECT_ONE_SHOT)


## Next frame (the queued icons are freed by then): lay out again, which renames what is now free.
func _rename_retry(phone, key: int) -> void:
	_rename_pending.erase(key)
	if is_instance_valid(phone):
		_apply(phone)


## Grey an icon out and put a layer on top that takes the tap and says `reason` ("" unlocks it). The game's own
## button is disabled too, so the pad can't open it either.
func _set_locked(icon: CanvasItem, reason: String) -> void:
	var layer: Control = icon.get_node_or_null(NodePath(LOCK_LAYER)) as Control
	if reason == "":
		if icon.has_meta(LOCK_META):
			icon.remove_meta(LOCK_META)
			icon.modulate = Color.WHITE
			if icon is BaseButton:
				(icon as BaseButton).disabled = false
		if layer != null:
			layer.queue_free()
		return
	icon.set_meta(LOCK_META, reason)
	icon.modulate = LOCK_MODULATE
	if icon is BaseButton:
		(icon as BaseButton).disabled = true
	if layer != null or not icon is Control:
		return
	layer = Control.new()
	layer.name = LOCK_LAYER
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or mb.pressed:
			return
		layer.accept_event()
		if is_instance_valid(icon) and icon.has_meta(LOCK_META):
			tap_locked(String(icon.get_meta(LOCK_META))))
	(icon as Control).add_child(layer)


## A tap on a locked icon: the reason as a toast and the game's error click.
func tap_locked(reason: String) -> void:
	hood.ui.toast(reason, 2)
	if Sfx != null:
		Sfx.play_ui(&"ui_error")


## Is this icon locked now (greyed out, tap refused)? For the tester.
func is_locked(phone, id: String) -> bool:
	var icon: Node = icon_of(phone, id)
	return icon != null and icon.has_meta(LOCK_META)


## The police look: a navy header with a red and blue light bar above the icons, in the phone's own font (the KASTEL
## look: the same in near black red, red and darker red; LOOKS). Put in the
## home screen's column just above the grid; nothing when the grid is not in a box (a game update moved it).
func _draw_look(phone, grid: Node) -> void:
	var parent := grid.get_parent()
	if parent == null:
		return
	var header: Control = parent.get_node_or_null(NodePath(LOOK_HEADER)) as Control
	var want: bool = net.active and LOOKS.has(_look)
	if header != null and (not want or String(header.get_meta(&"hood_rp_look", "police")) != _look):
		_arranging = true
		parent.remove_child(header)   # another look (or none): drawn again below
		_arranging = false
		header.queue_free()
		header = null
	if not want:
		return
	if header != null or not parent is BoxContainer:
		return
	var look: Dictionary = LOOKS[_look]
	header = PanelContainer.new()
	header.name = LOOK_HEADER
	header.set_meta(&"hood_rp_look", _look)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = look["bg"]
	style.border_color = look["border"]
	style.border_width_bottom = 2
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 0
	style.content_margin_bottom = 5
	header.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	header.add_child(col)
	var bar := HBoxContainer.new()   # the light bar: red left, blue right (KASTEL: red, darker red)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 0)
	for c: Color in look["bar"]:
		var light := ColorRect.new()
		light.color = c
		light.custom_minimum_size = Vector2(0, 4)
		light.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(light)
	col.add_child(bar)
	var title: Label = phone._mono_label(hood.t(String(look["title"])), 14, PhoneWindow.FG)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)
	var sub: Label = phone._mono_label(hood.t(String(look["sub"])), 11, PhoneWindow.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
	_arranging = true
	parent.add_child(header)
	parent.move_child(header, grid.get_index())
	_arranging = false


var _last_layout_log := ""

## One line each time the result changes: which icons show, and what hid the rest (finding a blank phone).
func _log_layout(phone, grid: Node, icons: Array, ids: Dictionary) -> void:
	var shown: Array = []
	var locked: Array = []
	var misnamed := 0
	for icon: Node in icons:
		if icon is CanvasItem and (icon as CanvasItem).visible:
			shown.append(String(ids[icon]))
			if icon.has_meta(LOCK_META):
				locked.append(String(ids[icon]))
		if String(icon.name) != "App_" + String(ids[icon]):
			misnamed += 1
	var line := "phone layout: rp %s, %d icons, showing %s, locked %s, slots %s, look %s, allowed %s, hidden %s, grid in tree %s size %s, misnamed %d" % [
		net.active, icons.size(), shown, locked, _slots.values(), _look if _look != "" else "game", _allowed, _hidden.keys(),
		(grid as CanvasItem).is_visible_in_tree() if grid is CanvasItem else "?", grid.get(&"size"), misnamed]
	if line != _last_layout_log:
		_last_layout_log = line
		hood.log_info(line, MOD)


## Is this app registered and its feature on (so it is really there for the player)?
func _app_on(id: String) -> bool:
	return net.active and hood.phone.apps.has(id) and (not FEATURE_OF.has(id) or net.feature_on(FEATURE_OF[id]))


# ------------------------------------------------------------------ apps

func _add_placeholder(id: String, label: String, glyph: StringName, title: String, about: String) -> void:
	hood.phone.add_app({"id": id, "label": label, "glyph": glyph,
		"build": func(page: VBoxContainer, ui) -> void:
			page.add_child(ui.title(title))
			page.add_child(_status_line(ui, hood.t("Coming soon.")))
			var list: VBoxContainer = _Row.list(ui, page)
			var text: Label = ui.phone._mono_label(hood.t(about), 13, PhoneWindow.DIM)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			list.add_child(ui.padded(text, 14, 10, 14, 0))
			page.add_child(_Row.back_hint(ui)),
	}, MOD)


func _build_soon(page: VBoxContainer, ui) -> void:
	var head: Control = _Row.header(hood.t("Coming soon"))
	page.add_child(head)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	page.add_child(_Row.back_hint(ui))
	var entry := {"head": head, "list": list}
	_soon_pages.append(entry)
	_fill_soon(entry)


## The roadmap as this phone shows it: a police phone gets roadmap.gd `for_police` (no illegal entries or lines).
func _soon_entries() -> Array:
	return _Roadmap.for_police(_Roadmap.SOON) if police_phone() else _Roadmap.SOON


## The categories with something in them on this phone: [{id, title, entries}].
func soon_groups() -> Array:
	var all := _soon_entries()
	var out: Array = []
	for group: Array in _Roadmap.GROUPS:
		var id := String(group[0])
		var entries := all.filter(func(e: Dictionary) -> bool: return String(e.get("group", "")) == id)
		if not entries.is_empty():
			out.append({"id": id, "title": String(group[1]), "entries": entries})
	return out


## Show a Coming soon screen: the categories, a category, or one entry of it. One this phone doesn't have shows the
## screen before it.
func open_soon(group := "", title := "") -> void:
	_soon_group = ""
	_soon_title = ""
	for g: Dictionary in soon_groups():
		if String(g["id"]) != group:
			continue
		_soon_group = group
		for e: Dictionary in g["entries"]:
			if String(e["title"]) == title:
				_soon_title = title
	_soon_pages = _soon_pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["list"]))
	for entry: Dictionary in _soon_pages:
		_fill_soon(entry)


## Which Coming soon screen shows: "", "<group>" or "<group>/<title>".
func soon_page() -> String:
	return _soon_group if _soon_title == "" else _soon_group + "/" + _soon_title


func _fill_soon(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var holder := list.get_parent()
	var scroll: Node = holder.get_parent() if holder != null else null
	if scroll is ScrollContainer:
		(scroll as ScrollContainer).scroll_vertical = 0   # a new screen starts at its top
	var head: Control = entry["head"]
	var groups := soon_groups()
	if _soon_group == "":
		_Row.set_header(head, hood.t("Coming soon"))
		var buttons: Array = []
		for g: Dictionary in groups:
			buttons.append({"id": g["id"], "title": hood.t(String(g["title"])), "press": open_soon.bind(String(g["id"]))})
		list.add_child(_Row.grid(buttons, {"columns": 2}))
		return
	for g: Dictionary in groups:
		if String(g["id"]) != _soon_group:
			continue
		if _soon_title == "":
			_Row.set_header(head, hood.t(String(g["title"])))
		for e: Dictionary in g["entries"]:
			if _soon_title == "":
				var state: Dictionary = STATES[e["state"]]
				list.add_child(_Row.row(hood.t(String(e["title"])), hood.t(String(state["text"])), state["color"],
					open_soon.bind(_soon_group, String(e["title"]))))
			elif String(e["title"]) == _soon_title:
				_Row.set_header(head, hood.t(_soon_title))
				_fill_soon_entry(list, e)


## One entry: its line, its state, then the three lists (an empty one is left out).
func _fill_soon_entry(list: VBoxContainer, e: Dictionary) -> void:
	var state: Dictionary = STATES[e["state"]]
	list.add_child(_Row.para(hood.t(String(e["line"]))))
	list.add_child(_Row.row(hood.t("State"), hood.t(String(state["text"])), state["color"], Callable(),
		hood.t(String(state["what"]))))
	for part: Array in [["Works in game", "works"], ["What it does", "testing"], ["Still to do", "todo"]]:
		var lines: Array = e.get(part[1], [])
		if lines.is_empty():
			continue
		list.add_child(_Row.head(hood.t(String(part[0]))))
		for line: Variant in lines:
			list.add_child(_Row.para("- " + hood.t(String(line))))


## Quick search: the categories, found by the names of what is in them too.
func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "soon", _search_rows)


func _search_rows() -> Array:
	var out: Array = []
	for g: Dictionary in soon_groups():
		var group := String(g["id"])
		var names := PackedStringArray()
		for e: Dictionary in g["entries"]:
			names.append(hood.t(String(e["title"])))
		out.append({"id": "soon_" + group, "title": hood.t(String(g["title"])), "app": SOON, "words": " ".join(names),
			"go": func(phone) -> void:
				open_app(phone, SOON)
				open_soon(group)})
	return out


## The white line under an app's title, as in the game's own apps ("Where to?").
func _status_line(ui, text: String) -> Control:
	var l: Label = ui.phone._mono_label(text, 13, PhoneWindow.FG)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return ui.padded(l, 10, 0, 10, 6)
