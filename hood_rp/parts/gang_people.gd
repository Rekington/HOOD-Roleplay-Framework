extends Node
## The people a gang hires (F8.5; switch `gang_people`; server modules/gang_people.gd, docs/gang_people.md). MIT, by Rekington.
##
## Two things: what they wear, and their screens on the gang's page.
##
## CLOTHES. The server spawns the game's own crew body and tells who is near which of the six map colours it wears
## (`gang_people_look` {rows: {body name: 0 to 5}}), nothing else. Here that body gets the Harbour Boys' jacket and bandana
## with our tint in place of their blue: the pieces of GangCatalog.member_worn_pieces, a grey cloth multiplied by `tint`,
## put on with CharacterVisual.set_worn_pieces. Each body has its own list, so nobody else changes colour.
##
## SCREENS, drawn by views/contacts.gd like the Territory ones (has_mode, title, back, settle, fill, gang_rows, gang_is).
## State: `gang_people` (see `view` in the server module).

const META := &"hood_rp_gang_people"
const CONTACTS := &"hood_rp_contacts"
const TURF_MAP := &"hood_rp_turf_map"
const FEATURE := "gang_people"
const HQ := "hq"
const HARBOUR := &"harbour"
const MODES := ["hired", "hired_pay", "hired_one", "hired_where", "hired_area"]
const LONG := 6                 # more places than this: the districts first
const LOOK_WAIT_MS := 10000     # a body whose colour came before it
const LOOK_EVERY := 0.25
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const GOOD := Color(0.36, 0.86, 0.46)
const WARN := Color(0.98, 0.80, 0.16)
const BAD := Color(0.86, 0.33, 0.30)

var hood
var net: Node
var _state := {}         # the last `gang_people`
var _gang_id := ""       # whose it is
var _key := ""           # hired_one, hired_where: who
var _area := ""          # hired_area: which district's places
var _looks := {}         # body name -> [colour, ticks ms until]
var _look_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("gang_people", _on_state)
	net.on("gang_people_look", _on_look)
	net.active_changed.connect(func(_now: bool) -> void:
		_state = {}
		_gang_id = ""
		_looks.clear())
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on() -> bool:
	return net != null and bool(net.active) and bool(net.feature_on(FEATURE))


# ------------------------------------------------------------------ the clothes

func _on_look(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("rows") is Dictionary or not _on():
		return
	var rows: Dictionary = (data as Dictionary)["rows"]
	for body: Variant in rows:
		if _looks.size() < 64:
			_looks[String(body)] = [int(rows[body]), Time.get_ticks_msec() + LOOK_WAIT_MS]
	_look_in = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_EVERY
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var called := String(node.name)
		if _looks.has(called) and dress(node, int((_looks[called] as Array)[0])):
			_looks.erase(called)
	for called: String in _looks.keys():
		if Time.get_ticks_msec() > int((_looks[called] as Array)[1]):
			_looks.erase(called)
	if _looks.is_empty():
		set_process(false)


## The Harbour Boys' clothes in one of the six colours on this one body. False while it can't be done yet.
func dress(node: Node, colour: int) -> bool:
	var npc := node as Npc
	if npc == null or npc.character == null or not npc.is_node_ready():
		return false
	npc.apply_random_look("random")
	npc.worn_string = GangCatalog.member_worn(HARBOUR)
	npc.character.set_worn_pieces(pieces(colour))
	return true


## The worn pieces in that colour, a fresh list each time.
func pieces(colour: int) -> Array:
	var out: Array = []
	for piece: Dictionary in GangCatalog.member_worn_pieces(HARBOUR):
		var mine := piece.duplicate()
		mine["tint"] = cloth(map_colour(colour))
		mine["grey"] = true
		out.append(mine)
	return out


## The colour the gang has on the territory map (parts/territory_map.gd GANGS).
func map_colour(colour: int) -> Color:
	var map: Variant = Engine.get_meta(TURF_MAP) if Engine.has_meta(TURF_MAP) else null
	if map is Object and is_instance_valid(map):
		var all: Variant = ((map as Object).get_script() as Script).get_script_constant_map().get("GANGS")
		if all is Array and not (all as Array).is_empty():
			return (all as Array)[posmod(colour, (all as Array).size())]
	return Color(0.8, 0.8, 0.8)


## The map's colours are pale and the grey cloth is dark: more of the colour, and brighter than white can be, as the
## Harbour Boys' own tint is (0.35, 0.7, 2.0).
static func cloth(colour: Color) -> Color:
	var strong := Color.from_hsv(colour.h, minf(colour.s * 1.5, 1.0), colour.v)
	return Color(strong.r * 1.6, strong.g * 1.6, strong.b * 1.6)


# ------------------------------------------------------------------ messages

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_state = data
	_redraw()


## contacts.gd, at every gang_state: another gang, or none, and what we hold is not ours to show any more.
func gang_is(gang_id: String) -> void:
	if gang_id == _gang_id:
		return
	_gang_id = gang_id
	_state = {}
	if gang_id != "":
		_ask({"op": "state"})


func _ask(data: Dictionary) -> void:
	if _on():
		net.request("gang_people", data)


func _redraw() -> void:
	var contacts := _contacts()
	if contacts != null and (MODES.has(String(contacts.get(&"_mode"))) or String(contacts.get(&"_mode")) == "gang"):
		contacts.call(&"_refresh")


# ------------------------------------------------------------------ the phone, for views/contacts.gd

func has_mode(mode: String) -> bool:
	return MODES.has(mode)


func gang_rows(contacts: Object, entry: Dictionary) -> void:
	if not _on() or bool(_gang(contacts).get("seized", false)):
		return
	var value := ""
	if bool(_state.get("ok", false)):
		value = String(hood.t("%d of %d")) % [_rows("people").size(), int(_state.get("max", 0))]
	contacts.call(&"_line", entry, hood.t("Hired people"), value, WHITE, _open)


func title(mode: String) -> String:
	match mode:
		"hired_pay":
			return hood.t("Wages")
		"hired_one", "hired_where":
			return String(_person().get("name", hood.t("Hired people")))
		"hired_area":
			return _area
	return hood.t("Hired people")


func back(mode: String) -> String:
	match mode:
		"hired":
			return "gang"
		"hired_where":
			return "hired_one"
		"hired_area":
			return "hired_where"
	return "hired"


## The mode that can be shown instead of `mode`.
func settle(contacts: Object, mode: String) -> String:
	var gang := _gang(contacts)
	if not _on() or (gang.get("gang", {}) as Dictionary).is_empty() or bool(gang.get("seized", false)):
		return "gang"
	if not bool(_state.get("ok", false)):
		return "hired"
	if mode in ["hired_one", "hired_where", "hired_area"] and _person().is_empty():
		return "hired"
	if mode in ["hired_where", "hired_area", "hired_pay"] and not bool(_state.get("may", false)):
		return "hired"
	if mode == "hired_area" and _in_area(_area).is_empty():
		return "hired_where"
	return mode


func fill(contacts: Object, entry: Dictionary, mode: String) -> void:
	if not bool(_state.get("ok", false)):
		contacts.call(&"_note", entry, String(_state.get("reason", hood.t("Asking the server..."))))
		return
	match mode:
		"hired_pay":
			_fill_pay(contacts, entry)
		"hired_one":
			_fill_one(contacts, entry)
		"hired_where":
			_fill_where(contacts, entry)
		"hired_area":
			for row: Dictionary in _in_area(_area):
				_place(contacts, entry, row)
		_:
			_fill_hired(contacts, entry)


func _open() -> void:
	_go("hired")
	_ask({"op": "state"})


func _fill_hired(contacts: Object, entry: Dictionary) -> void:
	var people := _rows("people")
	for row: Dictionary in people:
		contacts.call(&"_line", entry, String(row.get("name", "")), _left(int(row.get("left", 0))),
			WARN if int(row.get("left", 0)) <= 86400 else WHITE, _open_one.bind(String(row.get("key", ""))), _where(row))
	if people.is_empty():
		contacts.call(&"_note", entry, hood.t("Nobody works for the gang yet."))
	else:
		contacts.call(&"_note", entry, hood.t("The time is how long each is paid for. Unpaid, they walk off."))
	if not bool(_state.get("may", false)):
		contacts.call(&"_note", entry, hood.t("Your rank can't hire or post them."))
		return
	if String(_state.get("home", "")) == "":
		contacts.call(&"_note", entry, hood.t("Your gang needs a headquarters first."))
		return
	if not bool(_state.get("here", false)):
		contacts.call(&"_note", entry, String(hood.t("Hire and pay in person at %s.")) % String(_state.get("home", "")))
		return
	if not people.is_empty():
		contacts.call(&"_line", entry, hood.t("Pay the wages"), "", WHITE, _go.bind("hired_pay"))
	if people.size() < int(_state.get("max", 0)):
		var price := _money(int(_state.get("price", 0)))
		var lines := [String(hood.t("%s from your pockets, %d days of wages in it.")) % [price, int(_state.get("hire_days", 0))],
			String(hood.t("After that %s a day.")) % _money(int(_state.get("wage", 0)))]
		contacts.call(&"_act", entry, String(hood.t("Hire somebody (%s)")) % price,
			func() -> void: contacts.call(&"ask_sure", hood.t("Hire somebody"), lines, _ask.bind({"op": "hire"})))


func _fill_pay(contacts: Object, entry: Dictionary) -> void:
	contacts.call(&"_line", entry, hood.t("Wage a day, each"), _money(int(_state.get("wage", 0))))
	if not bool(_state.get("here", false)):
		contacts.call(&"_note", entry, String(hood.t("Pay in person at %s.")) % String(_state.get("home", "")))
		return
	var any := false
	var days := int(_state.get("days", 1))
	for row: Array in ([[1, "day_cost"], [days, "all_cost"]] if days > 1 else [[1, "day_cost"]]):
		var cost := int(_state.get(row[1], 0))
		if cost <= 0:
			continue
		any = true
		var said: String = hood.t("Everybody for a day (%s)") if int(row[0]) == 1 else hood.t("Everybody for %d days (%s)")
		contacts.call(&"_act", entry, said % ([_money(cost)] if int(row[0]) == 1 else [row[0], _money(cost)]),
			_ask.bind({"op": "pay", "days": row[0]}))
	contacts.call(&"_note", entry, hood.t("Counted from now. Who is paid longer keeps it.") if any
		else hood.t("Everybody is paid that far ahead."))


func _fill_one(contacts: Object, entry: Dictionary) -> void:
	var row := _person()
	contacts.call(&"_line", entry, hood.t("Stands at"), "", WHITE, Callable(), _where(row))
	contacts.call(&"_line", entry, hood.t("Paid for"), _left(int(row.get("left", 0))),
		WARN if int(row.get("left", 0)) <= 86400 else WHITE)
	if not bool(_state.get("may", false)):
		return
	contacts.call(&"_line", entry, hood.t("Send somewhere else"), "", WHITE, _go.bind("hired_where"))
	contacts.call(&"_act", entry, hood.t("Send away for good"), func() -> void:
		contacts.call(&"ask_sure", String(row.get("name", "")), [hood.t("They leave the gang."), hood.t("Nothing is paid back.")],
			_ask.bind({"op": "away", "key": _key})), BAD)


func _fill_where(contacts: Object, entry: Dictionary) -> void:
	_place(contacts, entry, {"id": HQ, "name": hood.t("The headquarters"), "there": -1})
	var places := _rows("places")
	if places.is_empty():
		contacts.call(&"_note", entry, hood.t("No other place pays you now."))
	elif places.size() <= LONG:
		for row: Dictionary in places:
			_place(contacts, entry, row)
	else:
		var areas := {}
		for row: Dictionary in places:
			areas[String(row.get("area", ""))] = int(areas.get(String(row.get("area", "")), 0)) + 1
		var names := areas.keys()
		names.sort()
		for called: String in names:
			contacts.call(&"_line", entry, called, str(areas[called]), WHITE, _open_area.bind(called))


## One place to stand at: a press sends them there. There already, or full: only said.
func _place(contacts: Object, entry: Dictionary, row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	var there := int(row.get("there", 0))
	var most := int(_state.get("post_max", 0))
	var value := ""
	var press := _send.bind(id)
	if String(_person().get("post", "")) == id:
		value = hood.t("Here now")
		press = Callable()
	elif there >= 0:
		value = String(hood.t("%d of %d")) % [there, most]
		if there >= most:
			press = Callable()
	contacts.call(&"_line", entry, String(row.get("name", "")), value, WHITE if press.is_valid() else GREY, press)


func _send(site: String) -> void:
	_ask({"op": "post", "key": _key, "site": site})
	_go("hired_one")


func _open_one(key: String) -> void:
	_key = key
	_go("hired_one")


func _open_area(called: String) -> void:
	_area = called
	_go("hired_area")


func _go(mode: String) -> void:
	var contacts := _contacts()
	if contacts != null:
		contacts.call(&"_go", mode)


# ------------------------------------------------------------------ helpers

func _contacts() -> Object:
	var found: Variant = Engine.get_meta(CONTACTS) if Engine.has_meta(CONTACTS) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _gang(contacts: Object) -> Dictionary:
	var gang: Variant = contacts.get(&"_gang")
	return gang if gang is Dictionary else {}


func _rows(key: String) -> Array:
	var rows: Variant = _state.get(key, [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _person() -> Dictionary:
	for row: Dictionary in _rows("people"):
		if String(row.get("key", "")) == _key:
			return row
	return {}


func _in_area(called: String) -> Array:
	return _rows("places").filter(func(row: Dictionary) -> bool: return String(row.get("area", "")) == called)


func _where(row: Dictionary) -> String:
	return hood.t("The headquarters") if String(row.get("post", "")) == HQ else String(row.get("place", ""))


func _left(seconds: int) -> String:
	return String(hood.t("%d d %d h")) % [seconds / 86400, seconds % 86400 / 3600] if seconds >= 86400 \
		else String(hood.t("%d h")) % (seconds / 3600)


static func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return "$" + digits + out
