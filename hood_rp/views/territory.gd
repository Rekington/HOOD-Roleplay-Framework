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
## members of a gang) and `territory_step` {on, seconds, label, gun}.

const META := &"hood_rp_territory"
const CONTACTS := &"hood_rp_contacts"
const FEATURE := "territory"
## turf (the first screen), turf_mine (what pays us), turf_claim (one of them), turf_city (the territories in groups),
## turf_group (one group), turf_area (one territory), turf_supply (who brings things in, modules/gang_plugs.gd).
const MODES := ["turf", "turf_supply", "turf_mine", "turf_claim", "turf_city", "turf_group", "turf_area"]
const LINES := {"guns": "Guns", "drugs": "Drugs"}   # modules/gang_plugs.gd
const LIST_MAX := 6        # more than this: by territory first
const GROUPS := ["held", "open", "gang", "harbour", "free", "neutral"]
const POLL := 2.0          # seconds between looks at where you stand, while the first screen is open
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
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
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
			_fill_area(contacts, entry)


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
		contacts.call(&"_line", entry, String(here.get("name", "")))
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
		contacts.call(&"_line", entry, hood.t("First claim"), hood.t("$%d") % int(_state.get("price", 0)))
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


func _claim_line(contacts: Object, entry: Dictionary, row: Dictionary, from: String) -> void:
	var value: String = hood.t("$%d") % int(row.get("pot", 0))
	var colour := GOOD
	if bool(row.get("asleep", false)):
		value = hood.t("Asleep")
		colour = BAD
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
	if not home:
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
		contacts.call(&"_line", entry, String(hood.t("Pick up $%d")) % int(errand.get("amount", 0)), _left(int(errand.get("left", 0))),
			WARN, Callable(), String(errand.get("name", "")))
	var quiet := int(row.get("quiet_left", 0))
	contacts.call(&"_line", entry, hood.t("Police stay away"), _left(quiet) if quiet > 0 else hood.t("Not paid"),
		GOOD if quiet > 0 else GREY)
	_note(contacts, entry, hood.t("Collect at any of its doors, on this phone.") if home
		else hood.t("Talk to the shopkeeper to collect, change the cut or pay for quiet."))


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
			var holder := String(row.get("owner", ""))
			var won := int(row.get("won", 0))
			contacts.call(&"_line", entry, String(row.get("name", "")), hood.t("Nobody") if holder == "" else holder,
				GREY if holder == "" else WARN, Callable(),
				String(hood.t("%d of %d doors pay you")) % [won, int(row.get("need", 0))] if won > 0 else "")
	if String(area.get("who", "")) == "neutral":
		_note(contacts, entry, hood.t("Nobody runs this part of town."))
	elif not bool(area.get("open", false)) and mine.is_empty():
		_note(contacts, entry, hood.t("Too far from your turf."))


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
	return hood.t("Free, too far")


func _group_colour(group: String) -> Color:
	match group:
		"held":
			return GOOD
		"open":
			return WHITE
		"gang", "harbour":
			return WARN
	return GREY


func _owner_word(row: Dictionary) -> String:
	if String(row.get("who", "")) == "mine":
		return hood.t("You")
	if String(row.get("who", "")) == "harbour":
		return hood.t("The Harbour Boys")
	var holder := String(row.get("owner", ""))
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
			hood.t("lower the gun to stop") if bool(_step["gun"]) else hood.t("walk off to stop")]
		_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)
	# the first screen follows where you stand
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL
	var contacts := _contacts()
	if contacts == null or not net.feature_on(FEATURE) or String(contacts.get(&"_mode")) != "turf" or _gang_id == "":
		return
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone != null and bool(phone.get(&"is_open")):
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
