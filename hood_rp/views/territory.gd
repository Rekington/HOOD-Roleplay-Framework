extends Node
## The Territory screens of Your Gang and the bar while you do something for it (J30, docs/territory.md; server
## modules/territory.gd, switch `territory`). They are screens of the Contacts app, as views/gang_deals.gd's are:
## views/contacts.gd owns the page, the header and Back, and asks this file for what is on them (MODES). With the switch
## off, on another server, on a police phone or on somebody else's phone nothing of it shows.
##
## Everything is done in person: shops by talking to the shopkeeper, or with EXTORT at gunpoint; what can be done at the
## flat door or in the lease you stand in is on the first screen, under "Right here".
##
## Messages: `territory` {op: "state"} | {op: "act", act}; server `territory` (the whole state, also pushed; only to
## members of a gang) and `territory_step` {on, seconds, label, gun}. With the server's switch `turf_homes_map` on (`homes` in
## the state) a territory is shown building by building, floor by floor, door by door: {op: "area", area} asks for one, and
## `territory_area` {ok, area, places, garages} is what this gang knows of it (server data/turf_map.gd).

const META := &"hood_rp_territory"
const CONTACTS := &"hood_rp_contacts"
const FEATURE := "territory"
## turf (the first screen), turf_mine (what pays us), turf_claim (one of them), turf_city (the territories in groups),
## turf_group (one group), turf_area (one territory), turf_supply (who brings things in, modules/gang_plugs.gd),
## turf_building (a block of homes), turf_floor (one floor of it), turf_garages (the garages of a territory).
const MODES := ["turf", "turf_supply", "turf_mine", "turf_claim", "turf_city", "turf_group", "turf_area",
	"turf_building", "turf_floor", "turf_garages"]
const AREA_MODES := ["turf_area", "turf_building", "turf_floor", "turf_garages"]   # drawn from the answer about one territory
const LINES := {"guns": "Guns", "drugs": "Drugs"}   # modules/gang_plugs.gd
const LIST_MAX := 6        # more than this: by territory first
const GROUPS := ["held", "open", "gang", "harbour", "free", "neutral"]
const POLL := 2.0          # seconds between looks at where you stand, or at the territory that is open
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const GOOD := Color(0.36, 0.86, 0.46)
const WARN := Color(0.98, 0.80, 0.16)
const BAD := Color(0.86, 0.33, 0.30)

var hood
var net: Node
var _Row: GDScript
var _state := {}        # the last `territory`
var _gang_id := ""      # whose it is
var _area := ""         # turf_area
var _area_from := ""    # the mode it was opened from
var _group := ""        # turf_group
var _site := ""         # turf_claim
var _site_from := ""
var _layout := {}       # the last `territory_area`
var _building := ""     # turf_building, turf_floor
var _building_from := ""
var _floor := 0         # turf_floor
var _poll := 0.0
var _step := {}         # what you are doing: {seconds, label, gun, from_ms}
var _hud: Control
var _hud_label: Label
var _hud_back: ColorRect
var _hud_fill: ColorRect


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("territory", _on_state)
	net.on("territory_step", _on_step)
	net.on("territory_area", _on_area)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_layout = {}
		_gang_id = ""
		_set_step({}))
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ messages

## contacts.gd, at every gang_state: another gang, or none, and what we hold is not ours to show any more.
func gang_is(gang_id: String) -> void:
	if gang_id == _gang_id:
		return
	_gang_id = gang_id
	_state = {}
	_layout = {}
	var marks: Variant = Engine.get_meta(&"hood_rp_turf_marks") if Engine.has_meta(&"hood_rp_turf_marks") else null
	if marks is Object and is_instance_valid(marks):
		(marks as Object).call(&"_end_way")
	if gang_id != "":
		ask_state()


func ask_state() -> void:
	if net.feature_on(FEATURE):
		net.request("territory", {"op": "state"})


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	if data == _state:
		return   # nothing new: the page stays as it is under the finger
	_state = data
	var contacts := _contacts()
	var mode := String(contacts.get(&"_mode")) if contacts != null else ""
	if MODES.has(mode) or mode == "gang":
		contacts.call(&"_refresh")


func _ask_area() -> void:
	if by_place() and _area != "":
		net.request("territory", {"op": "area", "area": _area})


func _on_area(data: Variant) -> void:
	if not data is Dictionary or data == _layout:
		return
	_layout = data
	var contacts := _contacts()
	if contacts != null and AREA_MODES.has(String(contacts.get(&"_mode"))):
		contacts.call(&"_refresh")


## Does the server show places one by one (its switch `turf_homes_map`)?
func by_place() -> bool:
	return bool(_state.get("ok", false)) and bool(_state.get("homes", false))


func _act_here(act: String) -> void:
	net.request("territory", {"op": "act", "act": act})


# ------------------------------------------------------------------ for contacts.gd

## The row this adds to the gang screen.
func gang_rows(contacts: Object, entry: Dictionary) -> void:
	if not net.feature_on(FEATURE) or bool(_gang(contacts).get("seized", false)):
		return
	var mine := _rows("mine").size()
	contacts.call(&"_line", entry, hood.t("Territory"), String(hood.t("%d pay you")) % mine if mine > 0 else "", WHITE, _open_first)
	if bool(_state.get("ok", false)):
		_biggest_line(contacts, entry)


## J30: the gang with the most districts, as the Territory page's own rows have it; more than one when they hold the same.
func _biggest_line(contacts: Object, entry: Dictionary) -> void:
	var most: Dictionary = _state.get("biggest", {})
	var names: Array = most.get("names", [])
	if names.is_empty():
		contacts.call(&"_line", entry, hood.t("The biggest gang"), hood.t("Nobody yet"), GREY)
		return
	var count := int(most.get("districts", 0))
	var who: String = ", ".join(PackedStringArray(names)) if names.size() <= 2 else String(hood.t("%d gangs")) % names.size()
	contacts.call(&"_line", entry, hood.t("The biggest gang"),
		hood.t("1 district") if count == 1 else String(hood.t("%d districts")) % count,
		GOOD if bool(most.get("mine", false)) else WARN, Callable(), who)


func has_mode(mode: String) -> bool:
	return MODES.has(mode)


func title(mode: String) -> String:
	match mode:
		"turf_supply":
			return hood.t("Supply")
		"turf_mine":
			return hood.t("What pays you")
		"turf_claim":
			return String(_find("mine", _site).get("name", ""))
		"turf_city":
			return hood.t("The city")
		"turf_group":
			return _group_title(_group)
		"turf_area":
			return String(_find("areas", _area).get("name", ""))
		"turf_building":
			return _building_name()
		"turf_floor":
			return _floor_name(_floor)
		"turf_garages":
			return hood.t("Garages")
	return hood.t("Territory")


## The screen Back goes to.
func back(mode: String) -> String:
	match mode:
		"turf":
			return "gang"
		"turf_claim":
			return _site_from if _site_from != "" else "turf_mine"
		"turf_group":
			return "turf_city"
		"turf_area":
			return _area_from if _area_from != "" else "turf_city"
		"turf_building":
			return _building_from if _building_from != "" else "turf_area"
		"turf_floor":
			return "turf_building"
		"turf_garages":
			return "turf_area"
	return "turf"


## The mode that can be shown instead of `mode`: one whose gang, claim or switch is gone falls back.
func settle(contacts: Object, mode: String) -> String:
	var gang := _gang(contacts)
	if (gang.get("gang", {}) as Dictionary).is_empty() or bool(gang.get("seized", false)) or not net.feature_on(FEATURE):
		return "gang"
	if mode != "turf" and not bool(_state.get("ok", false)):
		return "turf"
	if mode == "turf_supply" and _lines().is_empty():
		return "turf"
	if mode == "turf_claim" and _find("mine", _site).is_empty():
		return "turf_mine"
	if mode == "turf_area" and _find("areas", _area).is_empty():
		return "turf_city"
	if mode == "turf_group" and _in_group(_group).is_empty():
		return "turf_city"
	if mode != "turf_area" and AREA_MODES.has(mode):
		if not by_place() or _find("areas", _area).is_empty():
			return "turf_city"
		if mode == "turf_garages":
			return mode if not _garages().is_empty() else "turf_area"
		if _building_name() == "" or (_area_here() and _place(_building).is_empty()):
			return "turf_area"
		if mode == "turf_floor" and _on_floor(_floor).is_empty():
			return "turf_building"
	return mode


func fill(contacts: Object, entry: Dictionary, mode: String) -> void:
	match mode:
		"turf":
			_fill_first(contacts, entry)
		"turf_supply":
			_fill_supply(contacts, entry)
		"turf_mine":
			_fill_mine(contacts, entry)
		"turf_claim":
			_fill_claim(contacts, entry)
		"turf_city":
			_fill_city(contacts, entry)
		"turf_group":
			for row: Dictionary in _in_group(_group):
				_area_line(contacts, entry, row)
		"turf_area":
			if by_place():
				_fill_places(contacts, entry)
			else:
				_fill_area(contacts, entry)
		"turf_building":
			_fill_building(contacts, entry)
		"turf_floor":
			for row: Dictionary in _on_floor(_floor):
				_door_line(contacts, entry, row)
			_note(contacts, entry, hood.t("Tap a door to mark the way."))
		"turf_garages":
			for row: Dictionary in _garages():
				contacts.call(&"_line", entry, String(row.get("name", "")), "", WHITE, _mark.bind(row.get("at"), String(row.get("name", ""))))
			_note(contacts, entry, hood.t("Tap one to mark the way."))


# ------------------------------------------------------------------ screens

func _open_first() -> void:
	_contacts().call(&"_go", "turf")
	ask_state()


func _fill_first(contacts: Object, entry: Dictionary) -> void:
	if not bool(_state.get("ok", false)):
		_note(contacts, entry, String(_state.get("reason", hood.t("Asking the server..."))))
		return
	var rules: Dictionary = _state.get("rules", {})
	var here: Dictionary = _state.get("here", {})
	if not here.is_empty():
		_head(entry, hood.t("Right here"))
		contacts.call(&"_line", entry, String(here.get("name", "")),
			String(here.get("door", "")).replace("Door", "%s " % hood.t("Door")) if by_place() else "")
		for row: Variant in here.get("acts", []):
			if row is Array and (row as Array).size() == 2:
				contacts.call(&"_act", entry, hood.t(String(row[1])), _act_here.bind(String(row[0])))
		_head(entry, hood.t("Your turf"))
	var base: Dictionary = _state.get("base", {})
	if base.is_empty():
		contacts.call(&"_line", entry, hood.t("Set up in"), hood.t("Nowhere yet"), WARN)
		_note(contacts, entry, hood.t("The boss sets the gang up standing in a place you lease."))
	else:
		contacts.call(&"_line", entry, hood.t("Set up in"), String(_find("areas", String(base.get("area", ""))).get("name", "")),
			WHITE, Callable(), String(base.get("name", "")))
	var need := int(rules.get("members", 0))
	if int(_state.get("members", 0)) < need:
		_note(contacts, entry, String(hood.t("You need %d members to claim.")) % need)
	contacts.call(&"_line", entry, hood.t("Districts"),
		String(hood.t("%d of %d")) % [int(_state.get("used", 0)), int(rules.get("districts", 0))])
	var mine := _rows("mine")
	if mine.is_empty():
		_note(contacts, entry, hood.t("Talk to a shopkeeper, or knock on doors in a block of flats."))
	else:
		contacts.call(&"_line", entry, hood.t("What pays you"), str(mine.size()), GOOD, _go.bind("turf_mine"))
	var plugs := _rows("plugs")
	if not _lines().is_empty():
		var landed := plugs.filter(func(r: Dictionary) -> bool: return String(r.get("state", "")) == "ready").size()
		contacts.call(&"_line", entry, hood.t("Supply"), String(hood.t("%d to pick up")) % landed if landed > 0 else _own_line(),
			GOOD if landed > 0 else WHITE, _go.bind("turf_supply"))
	contacts.call(&"_line", entry, hood.t("The city"), "", WHITE, _go.bind("turf_city"))


## The city's two lines for bringing goods in: {need, have, guns, drugs}; {} while the server has none.
func _lines() -> Dictionary:
	var lines: Variant = _state.get("lines")
	return lines if lines is Dictionary else {}


## "Guns", "Drugs" or "".
func _own_line() -> String:
	for line: String in LINES:
		if String(_lines().get(line, "")) == "yours":
			return hood.t(String(LINES[line]))
	return ""


## Both lines, then one row for each shopkeeper who brings things in for the gang: where he is, how the order stands.
func _fill_supply(contacts: Object, entry: Dictionary) -> void:
	for line: String in LINES:
		match String(_lines().get(line, "")):
			"yours":
				contacts.call(&"_line", entry, hood.t(String(LINES[line])), hood.t("Yours"), GOOD)
			"taken":
				contacts.call(&"_line", entry, hood.t(String(LINES[line])), hood.t("Taken"), GREY)
			_:
				contacts.call(&"_line", entry, hood.t(String(LINES[line])), hood.t("Free"), WHITE)
	if _own_line() == "":
		var need := int(_lines().get("need", 0))
		if int(_lines().get("have", 0)) < need:
			_note(contacts, entry, String(hood.t("Hold %d districts to bring goods in.")) % need)
		elif _rows("plugs").is_empty():
			_note(contacts, entry, hood.t("You need a shopkeeper who pays you."))
		else:
			_note(contacts, entry, hood.t("Your boss asks one of these for a free line."))
	if not _rows("plugs").is_empty():
		_head(entry, hood.t("Your contacts"))
	for row: Dictionary in _rows("plugs"):
		var area := String(_find("areas", String(row.get("area", ""))).get("name", ""))
		var left := _left(int(row.get("left", 0)))
		var goods := "%d x %s" % [int(row.get("count", 0)), String(row.get("item", ""))]
		var value: String = hood.t("Ready to order")
		var colour := WHITE
		match String(row.get("state", "")):
			"none":
				value = ""
			"coming":
				value = left
				colour = WARN
				area += ", " + goods
			"ready":
				value = hood.t("Pick up")
				colour = GOOD
				area += ", " + goods
			"rest":
				value = String(hood.t("Again in %s")) % left
				colour = GREY
		contacts.call(&"_line", entry, String(row.get("name", "")), value, colour, Callable(), area)
	if _own_line() != "":
		_note(contacts, entry, hood.t("Ask in the shop. Cash first, pick it up there later."))


func _fill_mine(contacts: Object, entry: Dictionary) -> void:
	var mine := _rows("mine")
	var owing := mine.filter(func(row: Dictionary) -> bool: return not (row.get("errand", {}) as Dictionary).is_empty())
	if not owing.is_empty():
		_head(entry, hood.t("To pick up"))
		for row: Dictionary in owing:
			_errand_line(contacts, entry, row["errand"])
		_note(contacts, entry, hood.t("Tap one to mark the way."))
		_head(entry, hood.t("What pays you"))
	if mine.is_empty():
		_note(contacts, entry, hood.t("Nobody pays you yet."))
	elif mine.size() <= LIST_MAX:
		for row: Dictionary in mine:
			_claim_line(contacts, entry, row, "turf_mine")
	else:
		for area: Dictionary in _rows("areas"):
			var there := _of_area("mine", String(area.get("id", "")))
			if not there.is_empty():
				var pot := 0
				for row: Dictionary in there:
					pot += int(row.get("pot", 0))
				contacts.call(&"_line", entry, String(area.get("name", "")), hood.t("$%d") % pot, GOOD,
					_open_area.bind(String(area.get("id", "")), "turf_mine"), String(hood.t("%d pay you")) % there.size())


## What somebody owes one of our shopkeepers: who, where, how long. A tap marks the way.
func _errand_line(contacts: Object, entry: Dictionary, errand: Dictionary) -> void:
	var who := String(errand.get("name", ""))
	var place := String(errand.get("place", ""))
	var at: Variant = errand.get("at", [])
	contacts.call(&"_line", entry, String(hood.t("Pick up $%d")) % int(errand.get("amount", 0)), _left(int(errand.get("left", 0))), WARN,
		_mark.bind(at, who) if at is Array and (at as Array).size() == 3 else Callable(), who if place == "" else "%s, %s" % [who, place])


func _claim_line(contacts: Object, entry: Dictionary, row: Dictionary, from: String) -> void:
	var value: String = hood.t("$%d") % int(row.get("pot", 0))
	var colour := GOOD
	if bool(row.get("asleep", false)):
		value = hood.t("Asleep")
		colour = BAD
	elif String(row.get("deal", "")) == "ask":
		value = hood.t("Ask the owner")
		colour = WARN
	elif bool(row.get("short", false)) or int(row.get("wait_left", 0)) > 0:
		value = hood.t("Short")
		colour = WARN
	contacts.call(&"_line", entry, String(row.get("name", "")), value, colour, _open_claim.bind(String(row.get("id", "")), from))


func _fill_claim(contacts: Object, entry: Dictionary) -> void:
	var row := _find("mine", _site)
	var home := String(row.get("kind", "")) == "home"
	var asleep := bool(row.get("asleep", false))
	contacts.call(&"_line", entry, hood.t("District"), String(_find("areas", String(row.get("area", ""))).get("name", "")))
	contacts.call(&"_line", entry, hood.t("Waiting for you"), hood.t("$%d") % int(row.get("pot", 0)), GOOD)
	var deal := String(row.get("deal", ""))   # "" a shop of the city, "owner" its owner agreed, "ask" they didn't yet
	if deal != "":
		contacts.call(&"_line", entry, hood.t("The owner"), hood.t("Pays you") if deal == "owner" else hood.t("Ask them first"),
			GOOD if deal == "owner" else WARN)
	if not home and deal != "ask":
		contacts.call(&"_line", entry, hood.t("Your cut"), "%d%%" % int(row.get("cut", 0)))
	if asleep:
		contacts.call(&"_line", entry, hood.t("Asleep"), "", BAD)
		_note(contacts, entry, hood.t("Nobody collected for too long. Anybody may take it; collect to wake it."))
	else:
		contacts.call(&"_line", entry, hood.t("Falls asleep in"), _left(int(row.get("sleep_left", 0))))
	if int(row.get("wait_left", 0)) > 0:
		contacts.call(&"_line", entry, hood.t("Has the money in"), _left(int(row.get("wait_left", 0))), WARN)
	elif bool(row.get("short", false)):
		contacts.call(&"_line", entry, hood.t("Says"), hood.t("No money"), WARN)
	var errand: Dictionary = row.get("errand", {})
	if not errand.is_empty():
		_errand_line(contacts, entry, errand)
		_note(contacts, entry, hood.t("Tap it to mark the way."))
	var quiet := int(row.get("quiet_left", 0))
	contacts.call(&"_line", entry, hood.t("Police stay away"), _left(quiet) if quiet > 0 else hood.t("Not paid"),
		GOOD if quiet > 0 else GREY)
	var how := "Talk to the shopkeeper to collect, change the cut or pay for quiet."
	if home:
		how = "Collect at any of its doors, on this phone."
	elif deal == "ask":
		how = "It has a new owner. Go there while they are in."
	elif deal == "owner":
		how = "It pays you out of the till. A new cut needs the owner's yes."
	_note(contacts, entry, hood.t(how))
	_fill_took(contacts, entry, row)
	if not by_place():
		return
	if home:
		contacts.call(&"_act", entry, hood.t("Every door"), _open_building.bind(_site, String(row.get("area", "")), "turf_claim"))
	else:
		var mark := _find("marks", _site)
		if not mark.is_empty():
			contacts.call(&"_act", entry, hood.t("Mark the way"), _mark.bind(mark.get("at"), String(mark.get("name", ""))))


## The last collections there, newest first: who, how much, how long ago.
func _fill_took(contacts: Object, entry: Dictionary, row: Dictionary) -> void:
	var all: Variant = row.get("took", [])
	if not all is Array or (all as Array).is_empty():
		return
	_head(entry, hood.t("Last collections"))
	for took: Variant in all:
		if took is Dictionary:
			contacts.call(&"_line", entry, String(took.get("nick", "")), hood.t("$%d") % int(took.get("amount", 0)), WHITE, Callable(),
				_ago(int(took.get("ago", 0))))


func _ago(seconds: int) -> String:
	if seconds < 60:
		return hood.t("Just now")
	if seconds < 3600:
		return hood.t("%d min ago") % (seconds / 60)
	return hood.t("%d h ago") % (seconds / 3600) if seconds < 86400 else hood.t("%d d ago") % (seconds / 86400)


func _fill_city(contacts: Object, entry: Dictionary) -> void:
	for group: String in GROUPS:
		var some := _in_group(group)
		if not some.is_empty():
			contacts.call(&"_line", entry, _group_title(group), str(some.size()), _group_colour(group), _open_group.bind(group))


func _area_line(contacts: Object, entry: Dictionary, row: Dictionary) -> void:
	contacts.call(&"_line", entry, String(row.get("name", "")), _owner_word(row), _owner_colour(row),
		_open_area.bind(String(row.get("id", "")), "turf_group"))


func _fill_area(contacts: Object, entry: Dictionary) -> void:
	var area := _find("areas", _area)
	contacts.call(&"_line", entry, hood.t("Held by"), _owner_word(area), _owner_colour(area))
	var mine := _of_area("mine", _area)
	if not mine.is_empty():
		_head(entry, hood.t("What pays you"))
		for row: Dictionary in mine:
			_claim_line(contacts, entry, row, "turf_area")
	var others := _of_area("places", _area)
	if not others.is_empty():
		_head(entry, hood.t("Other places"))
		for row: Dictionary in others:
			var won := int(row.get("won", 0))
			contacts.call(&"_line", entry, String(row.get("name", "")), _payer_word(row), WARN if _payer_named(row) else GREY, Callable(),
				String(hood.t("%d of %d doors pay you")) % [won, int(row.get("need", 0))] if won > 0 else _asked_word(row))
		if others.any(func(row: Dictionary) -> bool: return not bool(row.get("known", false))):
			_note(contacts, entry, hood.t("Ask at the shop or the flat door who they pay."))
	if String(area.get("who", "")) == "neutral":
		_note(contacts, entry, hood.t("Nobody runs this part of town."))
	elif not bool(area.get("open", false)) and mine.is_empty():
		_note(contacts, entry, hood.t("Too far from your turf."))


# ------------------------------------------------------------------ place by place (server switch `turf_homes_map`)

## One territory: what pays us, its blocks of homes, the other shops and bars, its garages.
func _fill_places(contacts: Object, entry: Dictionary) -> void:
	var area := _find("areas", _area)
	contacts.call(&"_line", entry, hood.t("Held by"), _owner_word(area), _owner_colour(area), Callable(),
		_ago_word(area) if String(area.get("who", "")) == "harbour" else "")
	var mine := _of_area("mine", _area)
	if not mine.is_empty():
		_head(entry, hood.t("What pays you"))
		for row: Dictionary in mine:
			_claim_line(contacts, entry, row, "turf_area")
	if not _area_here():
		_note(contacts, entry, hood.t("Asking the server..."))
		return
	var unasked := false
	for part: Array in [[true, "Homes"], [false, "Shops and bars"]]:
		var some := _places().filter(func(r: Dictionary) -> bool:
			return (String(r.get("kind", "")) == "home") == bool(part[0]) and _find("mine", String(r.get("id", ""))).is_empty())
		if some.is_empty():
			continue
		_head(entry, hood.t(String(part[1])))
		for row: Dictionary in some:
			var press: Callable = _open_building.bind(String(row.get("id", "")), _area, "turf_area") if bool(part[0]) \
				else _mark.bind(row.get("at"), String(row.get("name", "")))
			var paid := _doors(row).filter(func(d: Dictionary) -> bool: return String(d.get("what", "")) == "pays").size()
			unasked = unasked or String(row.get("what", "")) == ""
			contacts.call(&"_line", entry, String(row.get("name", "")), _what_word(row), _what_colour(row), press,
				String(hood.t("%d of %d doors pay you")) % [paid, int(row.get("need", 0))] if paid > 0 else _ago_word(row))
	if not _garages().is_empty():
		_head(entry, hood.t("Other places"))
		contacts.call(&"_line", entry, hood.t("Garages"), str(_garages().size()), WHITE, _go.bind("turf_garages"))
	if unasked:
		_note(contacts, entry, hood.t("Ask at the shop or the flat door who they pay."))
	if String(area.get("who", "")) == "neutral":
		_note(contacts, entry, hood.t("Nobody runs this part of town."))
	elif not bool(area.get("open", false)) and mine.is_empty():
		_note(contacts, entry, hood.t("Too far from your turf."))


## A block of homes: its floors from the bottom up; a small house shows its doors at once.
func _fill_building(contacts: Object, entry: Dictionary) -> void:
	if not _area_here():
		_note(contacts, entry, hood.t("Asking the server..."))
		return
	var row := _place(_building)
	var doors := _doors(row)
	var ours := String(row.get("what", "")) in ["pays", "asleep"]
	contacts.call(&"_line", entry, hood.t("The block"), _what_word(row), _what_colour(row), Callable(), _ago_word(row))
	if not ours:
		var paid := doors.filter(func(d: Dictionary) -> bool: return String(d.get("what", "")) == "pays").size()
		contacts.call(&"_line", entry, hood.t("Doors that pay you"), String(hood.t("%d of %d")) % [paid, int(row.get("need", 0))],
			GOOD if paid > 0 else GREY)
	if doors.is_empty():
		_note(contacts, entry, hood.t("No doors to knock at now."))
		return
	var floors: Array = []
	for door: Dictionary in doors:
		if not floors.has(int(door.get("floor", 0))):
			floors.append(int(door.get("floor", 0)))
	for level: int in floors:
		var some := _on_floor(level)
		if doors.size() <= LIST_MAX:
			_head(entry, _floor_name(level))
			for door: Dictionary in some:
				_door_line(contacts, entry, door)
			continue
		var paid := some.filter(func(d: Dictionary) -> bool: return String(d.get("what", "")) == "pays").size()
		var value := String(hood.t("%d doors")) % some.size() if some.size() != 1 else String(hood.t("1 door"))
		contacts.call(&"_line", entry, _floor_name(level), value, WHITE, _open_floor.bind(level),
			String(hood.t("%d pay you")) % paid if paid > 0 and not ours else "")
	if doors.size() <= LIST_MAX:
		_note(contacts, entry, hood.t("Tap a door to mark the way."))


## One home: what was said at its door, and the way there.
func _door_line(contacts: Object, entry: Dictionary, row: Dictionary) -> void:
	var detail := _ago_word(row)
	match String(row.get("what", "")):
		"pays":
			if row.has("left"):
				detail = String(hood.t("Counts for %s more")) % _left(int(row["left"]))
		"no":
			detail = String(hood.t("Ask again in %s")) % _left(int(row.get("left", 0)))
			if String(row.get("owner", "")) != "":
				detail = "%s. %s" % [String(hood.t("They pay %s")) % String(row["owner"]), detail]
	contacts.call(&"_line", entry, _door_title(row), _what_word(row), _what_colour(row),
		_mark.bind(row.get("at"), "%s, %s" % [_building_name(), _door_title(row)]), detail)


## What this gang knows of a place or a door: the server sends no more than that.
func _what_word(row: Dictionary) -> String:
	match String(row.get("what", "")):
		"pays":
			return hood.t("Ask them first") if bool(row.get("ask", false)) else hood.t("Pays you")
		"asleep":
			return hood.t("Asleep")
		"no":
			return hood.t("Said no")
		"asked":
			var holder := String(row.get("owner", ""))
			return holder if holder != "" else hood.t("Nobody")
	return hood.t("Not known")


func _what_colour(row: Dictionary) -> Color:
	match String(row.get("what", "")):
		"pays":
			return GOOD
		"asleep", "no":
			return BAD
		"asked":
			return WARN if String(row.get("owner", "")) != "" else GREY
	return GREY


## How old it is, "" for what is not from asking.
func _ago_word(row: Dictionary) -> String:
	if not row.has("hours") or String(row.get("what", "asked")) == "":
		return ""
	var hours := int(row["hours"])
	if hours < 1:
		return hood.t("Asked just now")
	return String(hood.t("Asked %d h ago")) % hours if hours < 48 else String(hood.t("Asked %d d ago")) % floori(hours / 24.0)


func _area_here() -> bool:
	return bool(_layout.get("ok", false)) and String(_layout.get("area", "")) == _area


func _places() -> Array:
	var rows: Variant = _layout.get("places", []) if _area_here() else []
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _garages() -> Array:
	var rows: Variant = _layout.get("garages", []) if _area_here() else []
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _place(id: String) -> Dictionary:
	for row: Dictionary in _places():
		if String(row.get("id", "")) == id:
			return row
	return {}


func _doors(place: Dictionary) -> Array:
	var rows: Variant = place.get("doors", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _on_floor(level: int) -> Array:
	return _doors(_place(_building)).filter(func(r: Dictionary) -> bool: return int(r.get("floor", 0)) == level)


## Known from the answer about the territory, or before that from what pays us.
func _building_name() -> String:
	var row := _place(_building)
	return String(row.get("name", "")) if not row.is_empty() else String(_find("mine", _building).get("name", ""))


func _floor_name(level: int) -> String:
	return hood.t("Ground floor") if level <= 0 else String(hood.t("Floor %d")) % level


func _door_title(row: Dictionary) -> String:
	return String(row.get("name", "")).replace("Door ", "%s " % hood.t("Door"))


func _open_building(id: String, area: String, from: String) -> void:
	_building = id
	_building_from = from
	_area = area
	_ask_area()
	_go("turf_building")


func _open_floor(level: int) -> void:
	_floor = level
	_go("turf_floor")


## The way to a place, on this player's map only (parts/turf_marks.gd): the game's own marker is shown to everybody.
func _mark(at: Variant, place: String) -> void:
	var marks: Variant = Engine.get_meta(&"hood_rp_turf_marks") if Engine.has_meta(&"hood_rp_turf_marks") else null
	if not at is Array or (at as Array).size() < 3 or not marks is Object or not is_instance_valid(marks):
		return
	(marks as Object).call(&"way", Vector3(float(at[0]), float(at[1]), float(at[2])), place)


# ------------------------------------------------------------------ groups of territories

## Each territory stands in one group only, the first that fits.
func _in_group(group: String) -> Array:
	return _rows("areas").filter(func(row: Dictionary) -> bool: return _group_of(row) == group)


func _group_of(row: Dictionary) -> String:
	if bool(row.get("held", false)):
		return "held"
	if bool(row.get("open", false)):
		return "open"
	var who := String(row.get("who", ""))
	return who if GROUPS.has(who) else "free"


func _group_title(group: String) -> String:
	match group:
		"held":
			return hood.t("Where you are paid")
		"open":
			return hood.t("You can claim here")
		"gang":
			return hood.t("Other gangs")
		"harbour":
			return hood.t("The Harbour Boys")
		"neutral":
			return hood.t("Nobody's")
	return hood.t("Nobody known, too far") if by_place() else hood.t("Free, too far")


func _group_colour(group: String) -> Color:
	match group:
		"held":
			return GOOD
		"open":
			return WHITE
		"gang", "harbour":
			return WARN
	return GREY


## Who a single place pays, as this gang found it out there; "Not known" until then. The server sends no more than that.
func _payer_word(row: Dictionary) -> String:
	if not bool(row.get("known", false)):
		return hood.t("Not known")
	var holder := String(row.get("owner", ""))
	return holder if holder != "" else hood.t("Nobody")


func _payer_named(row: Dictionary) -> bool:
	return bool(row.get("known", false)) and String(row.get("owner", "")) != ""


## How old that is: it may have changed since.
func _asked_word(row: Dictionary) -> String:
	if not bool(row.get("known", false)):
		return ""
	var days := int(row.get("days", 0))
	return hood.t("Asked today") if days <= 0 else String(hood.t("Asked %d d ago")) % days


func _owner_word(row: Dictionary) -> String:
	if String(row.get("who", "")) == "mine":
		return hood.t("You")
	if String(row.get("who", "")) == "harbour":
		return hood.t("The Harbour Boys")
	var holder := String(row.get("owner", ""))
	if holder == "" and by_place() and String(row.get("who", "")) != "neutral":
		return hood.t("Nobody known")   # the Harbour Boys may be there: that has to be found
	return holder if holder != "" else hood.t("Nobody")


func _owner_colour(row: Dictionary) -> Color:
	match String(row.get("who", "")):
		"mine":
			return GOOD
		"gang", "harbour":
			return WARN
	return GREY


# ------------------------------------------------------------------ the bar

func _on_step(data: Variant) -> void:
	if data is Dictionary:
		_set_step(data if bool((data as Dictionary).get("on", false)) else {})


func _set_step(d: Dictionary) -> void:
	_step = {}
	if not d.is_empty():
		_step = {"seconds": maxf(float(d.get("seconds", 5.0)), 0.5), "label": String(d.get("label", "")),
			"gun": bool(d.get("gun", false)), "from_ms": Time.get_ticks_msec()}
	if is_instance_valid(_hud):
		_hud.visible = not _step.is_empty()


## The same line and bar as collecting evidence (views/investigations.gd) and kitting up (views/kit.gd).
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpTurfHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = hood.ui.text("", false)
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_label)
	_hud_back = ColorRect.new()
	_hud_back.color = UITheme.PANEL_LIGHT
	_hud_back.custom_minimum_size = Vector2(320, 8)
	_hud_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_back)
	_hud_fill = ColorRect.new()
	_hud_fill.color = UITheme.ACCENT
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill.size = Vector2(0, 8)
	_hud_back.add_child(_hud_fill)
	root.visible = not _step.is_empty()
	_hud = root
	return root


func _process(delta: float) -> void:
	if not _step.is_empty() and is_instance_valid(_hud):
		var done := clampf((Time.get_ticks_msec() - int(_step["from_ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
		_hud_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(),
			hood.t("leave or put the gun away to stop") if bool(_step["gun"]) else hood.t("walk off to stop")]
		_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)
	# the first screen follows where you stand
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL
	var contacts := _contacts()
	if contacts == null or not net.feature_on(FEATURE) or _gang_id == "":
		return
	var mode := String(contacts.get(&"_mode"))
	var places := by_place() and AREA_MODES.has(mode)
	if mode != "turf" and not places:
		return
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null or not bool(phone.get(&"is_open")):
		return
	if places:
		_ask_area()
	else:
		ask_state()


# ------------------------------------------------------------------ helpers

func _go(mode: String) -> void:
	_contacts().call(&"_go", mode)


func _open_group(group: String) -> void:
	_group = group
	_go("turf_group")


func _open_area(area: String, from: String) -> void:
	_area = area
	_area_from = from
	_ask_area()
	_go("turf_area")


func _open_claim(site: String, from: String) -> void:
	_site = site
	_site_from = from
	_go("turf_claim")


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


func _rows(key: String) -> Array:
	var rows: Variant = _state.get(key, [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _of_area(key: String, area: String) -> Array:
	return _rows(key).filter(func(r: Dictionary) -> bool: return String(r.get("area", "")) == area)


func _find(key: String, id: String) -> Dictionary:
	for row: Dictionary in _rows(key):
		if String(row.get("id", "")) == id:
			return row
	return {}


func _left(seconds: int) -> String:
	if seconds < 3600:
		return hood.t("%d min") % maxi(ceili(seconds / 60.0), 1)
	var hours := ceili(seconds / 3600.0)
	return hood.t("%d h") % hours if hours < 48 else hood.t("%d d") % ceili(hours / 24.0)
