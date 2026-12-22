extends Node
## Careers and Records on the in-game phone (feature switch `careers`). Built from the phone kit (phone_row.gd,
## docs/phone_kit.md): a row's state is on its right, a long licence name wraps and is never cut. The server checks
## everything (hood_rp_server modules/careers.gd); this only asks and shows.
##
## Careers (everyone): since v0.2.104 a section of the Services app (views/stats.gd), not an app of its own. Services
## gives it a box with `embed(box, ui)`, opens it with `open_careers()` and steps Back through `careers_back()`.
##   1. Your career: your record in one row, your free licence point (a new character's first level 1 licence costs
##      nothing), then one row per legal job with the licence you hold and the next one's state.
##   2. One job: its three licences by their full name: Held, Suspended (a felony), the price (green if your cash covers
##      it), Locked or Blocked, each with why.
##   3. One licence: what it is, the price, your cash, and Buy.
##   Under the weapon licences, "Your guns and phones": views/serial_papers.gd draws those screens in this list.
##   M29: before it, one row per certificate the server lists (the LSSMD): Held with the score, or Not held.
## Records (`hood_rp_records`, police only; the server says who with `records_access`):
##   1. Search: a text box (a LineEdit styled like the phone, for its look only) with live suggestions from the
##      server: players near you first, then online, then everyone. Empty: the players around you.
##   2. A record: open warrants and the ID card, then a button per part of the file (PARTS: felonies, licences,
##      registered guns, latest entries), each a screen of its own.
##   3. Revoke (2026-12-09, switch `licence_revoke`): when the server's `revoke` block says this officer may, a Revoke
##      button per job under the licences; then a reason (presets, or typed in the same box as the search), then a confirm.
## Licence pricing per job (switch `licence_scaling`): a job row says "2nd job x2", a licence's page shows the base
## price and what your Nth job pays. A revoked licence shows Revoked with the date it ends.
## Back steps out one screen (loader api/phone.gd `on_back`).
##
## Typing: tap the search box. Keys come from parts/phone_keys.gd (see why there), the real keyboard, and go to
## _search_key; nothing depends on the box having focus (the phone screen is a SubViewport that gets mouse events
## only). Enter searches and stops typing, Esc stops typing. Typing stops when the page is left.
##
## Messages: careers_get, licence_buy {licence}, records_search {text}, records_get {number}, licence_revoke {number,
## job, reason}; answers careers_state, careers_result, records_access, records_suggest, records_record,
## licence_revoke_result.

const MOD := "hood_rp"
const CAREERS_ID := "hood_rp_careers"
const RECORDS_ID := "hood_rp_records"
const FEATURE := "careers"
## Job names. A job not listed shows its id.
const JOBS := {
	"courier": "Courier",
	"scrap": "Maintenance",
	"trash": "Trash Collector",
	"locksmith": "Locksmith",
	"taxi": "Cabbie",
}
## The legal weapon licences (careers_state `weapons`: Pistol, Shotgun, Rifle, 2026-12-11), shown like a job of their
## own under the jobs. There are no illegal ones (J35).
const WEAPONS := "weapons"
## State colours, as in the Jobs app.
const WHITE := Color(0.93, 0.92, 0.86)
const GREEN := Color(0.36, 0.86, 0.46)
const RED := Color(0.86, 0.33, 0.30)
## The parts of a record with a screen of their own: the record's key -> name.
const PARTS := {"felonies": "Felonies", "licences": "Licences", "guns": "Registered guns", "history": "Latest"}
## Seconds after the last key before the search is sent, and between refreshes of the open search (distances).
const TYPE_PAUSE := 0.25
const SEARCH_REFRESH := 3.0
const FIELD_MAX := 40
## How often icon visibility is re-applied (s): the layout and other views also touch the grid.
const ICONS_EVERY := 0.5
## Reasons an officer can pick for a licence revoke (or type their own).
const REVOKE_REASONS := ["Break-in", "Picked a door during a crime", "Heist", "Store robbery"]
const REASON_MAX := 60
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

var hood
var net: Node
var _Row: GDScript
var _careers_pages: Array[Dictionary] = []   # {page, ui, list, status, pad, head}
var _records_pages: Array[Dictionary] = []   # {page, ui, list, status, pad, head, field, field_box}
var _icons := {}                             # app id -> [icon buttons on built phones]

# careers
var _state := {}                # the last careers_state
var _c_status := ""
var _c_mode := "jobs"           # "jobs", "job", "licence" or "papers"
var _job := ""
var _licence := ""

# records
var _records_on := false        # the server says this player is police
var _r_status := ""
var _r_mode := "search"         # "search", "record", "part", "revoke" (picking a reason) or "confirm"
var _part := ""                 # the part of the record that shows, or is under the revoke (PARTS)
var _query := ""
var _search_in := -1.0          # seconds until the pending search is sent, < 0 = none
var _refresh_in := SEARCH_REFRESH
var _results: Array = []
var _record := {}
var _revoke_job := ""           # the job whose licences are being revoked
var _reason := ""               # the revoke reason, picked or typed
var _icons_in := ICONS_EVERY


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_careers_view", self)
	var added: bool = hood.phone.add_app({"id": RECORDS_ID, "label": "Records", "glyph": &"person",
		"build": _build_records, "on_open": _open_records, "on_back": _back_records}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Records app", MOD)
		return
	hood.phone.on_built(_on_phone_built)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(func(key: String, _v: Variant) -> void:
		if key == "features":
			_apply_icons()
			_refresh())
	net.on("careers_state", _on_careers_state)
	net.on("careers_result", _on_careers_result)
	net.on("records_access", _on_records_access)
	net.on("records_suggest", _on_records_suggest)
	net.on("records_record", _on_records_record)
	net.on("licence_revoke_result", _on_revoke_result)


func _exit_tree() -> void:
	_stop_typing()
	if Engine.has_meta(&"hood_rp_careers_view") and Engine.get_meta(&"hood_rp_careers_view") == self:
		Engine.remove_meta(&"hood_rp_careers_view")


# ------------------------------------------------------------------ for the Services app (views/stats.gd)

## Draw the Careers screens into `box` (a column of the Services page): header, status line and list, no back hint.
func embed(box: VBoxContainer, ui) -> void:
	var entry := _head(box, ui, hood.t("Careers"))
	entry["list"] = _Row.column(_Row.list(ui, box))
	_careers_pages.append(entry)
	_fill_careers(entry)


## Services opened its Careers section: the first screen, and ask the server.
func open_careers() -> void:
	_open_careers(null, null)


## Back in the Careers section: true while Careers had a screen to step back from.
func careers_back() -> bool:
	return _back_careers(null, null)


func _process(delta: float) -> void:
	_icons_in -= delta
	if _icons_in <= 0.0:
		_icons_in = ICONS_EVERY
		_apply_icons()
	if _search_in >= 0.0:
		_search_in -= delta
		if _search_in < 0.0:
			_send_search()
	elif _r_mode == "search" and _records_visible():
		_refresh_in -= delta
		if _refresh_in <= 0.0:
			_send_search()


func _enabled() -> bool:
	return net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ icons

func _on_phone_built(phone, _root: Control) -> void:
	for id: String in [RECORDS_ID]:
		var icon: Node = _icon_of(phone, id)
		if icon is CanvasItem:
			var list: Array = _icons.get(id, [])
			list.append(icon)
			_icons[id] = list
	_apply_icons()


## The live icon on this phone's grid that opens app `id`: by id through phone_layout.gd `icon_of` (right after a
## rebuild the icons can still carry generated names), else by its "App_<id>" name.
func _icon_of(phone, id: String) -> Node:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and is_instance_valid(layout) and layout.has_method(&"icon_of"):
		return layout.call(&"icon_of", phone, id)
	var grid: Variant = phone.get(&"_apps_box") if phone != null else null
	return (grid as Node).get_node_or_null(NodePath("App_" + id)) if grid is Node else null


## Careers shows on RP servers with careers on; Records only for police. Both respect the layout's police-on-duty
## restriction (phone_layout.gd `restrict`, read from its `_allowed`).
func _apply_icons() -> void:
	return   # phone_layout.gd owns every icon now (nine-icon phone, NESTED apps); kept for the call sites
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var allowed: Variant = layout.get(&"_allowed") if layout != null else null
	for id: String in _icons:
		var show := _enabled() and (id == CAREERS_ID or _records_on)
		if show and allowed is Array and not (allowed as Array).is_empty() and not (allowed as Array).has(id):
			show = false
		var alive: Array = (_icons[id] as Array).filter(func(icon) -> bool: return is_instance_valid(icon))
		_icons[id] = alive
		for icon: CanvasItem in alive:
			if icon.visible != show:
				icon.visible = show


func _on_active_changed(_on: bool) -> void:
	if not net.active:
		_records_on = false
		_state = {}
	_c_mode = "jobs"
	_r_mode = "search"
	_c_status = ""
	_r_status = ""
	_apply_icons()
	_refresh()


func _refresh() -> void:
	_careers_pages = _careers_pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["page"]))
	for entry: Dictionary in _careers_pages:
		_fill_careers(entry)
	_records_pages = _records_pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["page"]))
	for entry: Dictionary in _records_pages:
		_fill_records(entry)


## The header every page gets, and a line under it that shows only when there is something to say (_top).
func _head(page: VBoxContainer, ui, text: String) -> Dictionary:
	var head: Control = _Row.header(text)
	page.add_child(head)
	var status: Label = _Row.para("", WHITE, true)
	var pad: Control = ui.padded(status, _Row.MARGIN, 4, _Row.MARGIN, 4)
	pad.visible = false
	page.add_child(pad)
	return {"page": page, "ui": ui, "status": status, "pad": pad, "head": head}


func _top(entry: Dictionary, title: String, say: String) -> void:
	_Row.set_header(entry["head"], title)
	(entry["status"] as Label).text = say
	(entry["pad"] as Control).visible = say != ""


func _clear(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()


# ------------------------------------------------------------------ Careers

func _open_careers(_page: Control, _phone) -> void:
	_c_mode = "jobs"
	_c_status = ""
	if _enabled() and not net.request("careers_get", {}):
		_c_status = hood.t("Not connected to an RP server.")
	_refresh()


func _back_careers(_page: Control, _phone) -> bool:
	if _c_mode == "papers":
		if not bool(_papers().call(&"back")):
			_c_mode = "jobs"
	elif _c_mode == "licence":
		_c_mode = "job"
	elif _c_mode == "job":
		_c_mode = "jobs"
	else:
		return false
	_c_status = ""
	_refresh()
	return true


func _on_careers_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool((data as Dictionary).get("ok", false)):
		_state = {}
		_c_status = String((data as Dictionary).get("reason", ""))
	else:
		_state = data
	_refresh()


func _on_careers_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	_c_status = String((data as Dictionary).get("reason", ""))
	hood.ui.toast(_c_status, 1 if ok else 2)   # 1 good, 2 warn
	if ok and _c_mode == "licence":
		_c_mode = "job"
	_refresh()


func _fill_careers(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	_clear(list)
	var title: String = hood.t("Careers")
	var say := _c_status
	if not net.active:
		say = hood.t("Careers work on HOOD RP servers only.")
	elif not net.feature_on(FEATURE):
		say = hood.t("Careers are switched off on this server.")
	elif _state.is_empty():
		if say == "":
			say = hood.t("Asking the licence office...")
	else:
		if _c_mode == "licence" and _licence_info(_licence).is_empty():
			_c_mode = "job"   # the server no longer lists it
		match _c_mode:
			"job":
				title = _job_name(_job)
				_fill_job(list)
			"licence":
				title = hood.t(String(_licence_info(_licence).get("title", "")))
				_fill_licence(list)
			"papers":
				title = String(_papers().call(&"title"))
				_papers().call(&"fill", list, entry["page"])
			_:
				_fill_jobs(list)
	_top(entry, title, say)


## Screen 1: the record in one row, then one row per job and the weapon licences.
func _fill_jobs(list: VBoxContainer) -> void:
	var rec: Dictionary = _state.get("record", {})
	var felony := bool(_state.get("felony", false))
	var bits: PackedStringArray = []
	for key: String in ["felonies", "warrants", "arrests", "tickets"]:
		if int(rec.get(key, 0)) > 0:
			bits.append("%d %s" % [int(rec[key]), hood.t(key)])
	list.add_child(_Row.row(hood.t("Your record"), hood.t("Felony") if felony else hood.t("Clean"),
		RED if felony else GREEN, Callable(), ", ".join(bits)))
	var points := int(_state.get("points", 0))
	if points > 0:
		list.add_child(_Row.row(hood.t("Free licence point"), str(points), GREEN, Callable(),
			hood.t("Pays for any level 1 licence")))
	list.add_child(_Row.head(hood.t("Pick a job")))
	for job: String in _jobs():
		var rows := _licences_of(job)
		var held := 0
		var next := {}
		for info: Dictionary in rows:
			if String(info["state"]) in ["owned", "suspended", "revoked"]:
				held = maxi(held, int(info["level"]))
			elif next.is_empty():
				next = info
		var level := int(rows[0].get("job_level", 0)) if not rows.is_empty() else 0
		var detail: String = hood.t("No licence yet") if held == 0 else hood.t("%s, licence %d of 3") \
			% [String(rows[held - 1]["title"]), held]
		detail += "\n" + hood.t("Job level %d") % level
		var order_line := _order_line(rows)
		if order_line != "":
			detail += ", " + order_line
		var state: Array = [hood.t("All held"), WHITE] if next.is_empty() else _state_of(next)
		if not rows.is_empty() and int(rows[0].get("until", 0)) != 0:
			state = [hood.t("Revoked"), RED]
			detail = hood.t("Revoked %s") % _until_text(int(rows[0]["until"]))
		list.add_child(_Row.row(_job_name(job), state[0], state[1], _open_job.bind(job), detail, _job_mark(job)))
	_gun_row(list)
	_cert_rows(list)
	if _papers() != null and bool(_papers().call(&"is_on")):
		var papers: Array = _papers().call(&"mark")
		list.add_child(_Row.row(hood.t("Your guns and phones"), String(papers[0]), papers[1], _open_papers, String(papers[2]),
			{"glyph": &"pistol"}))


## The weapon licences row under the jobs: the highest held, and the next one's price (or Revoked, Blocked, Locked); it
## opens the three legal levels.
func _gun_row(list: VBoxContainer) -> void:
	var rows := _licences_of(WEAPONS)
	if rows.is_empty():
		return
	var held := 0
	var detail: String = hood.t("No licence yet")
	var next := {}
	var revoked := false
	for info: Dictionary in rows:
		match String(info.get("state", "")):
			"owned":
				if int(info.get("level", 0)) >= held:
					held = int(info.get("level", 0))
					detail = hood.t("%s, licence %d of 3") % [hood.t(String(info.get("title", ""))), held]
			"revoked":
				revoked = true
			_:
				if next.is_empty():
					next = info
	var state: Array = [hood.t("All held"), WHITE]
	if revoked:
		state = [hood.t("Revoked"), RED]
		detail = hood.t(String(rows[0].get("reason", "")))
	elif not next.is_empty():
		state = _state_of(next)
		if String(next.get("state", "")) == "blocked":
			detail = hood.t(String(next.get("reason", "")))
	list.add_child(_Row.row(_job_name(WEAPONS), state[0], state[1], _open_job.bind(WEAPONS), detail, _job_mark(WEAPONS)))


## M29: the certificates the server lists (careers_state `certificates`: the LSSMD from modules/lssmd.gd), one row each
## under the weapon licences: Held with the score, or Not held with where to earn it. Nothing to press: it is earned
## at the hardware store, and listed for callouts under Computing in Services.
func _cert_rows(list: VBoxContainer) -> void:
	var certs: Variant = _state.get("certificates", [])
	if not certs is Array:
		return
	for raw: Variant in certs:
		if not raw is Dictionary:
			continue
		var c: Dictionary = raw
		var held := bool(c.get("held", false))
		var detail: String = hood.t("Passed %d of %d") % [int(c.get("score", 0)), int(c.get("of", 0))] if held \
			else hood.t(String(c.get("how", "")))
		list.add_child(_Row.row(hood.t(String(c.get("title", "?"))), hood.t("Held") if held else hood.t("Not held"),
			GREEN if held else WHITE, Callable(), detail))


## What the right side of a licence's row says, and its colour: [text, colour].
func _state_of(info: Dictionary) -> Array:
	match String(info.get("state", "")):
		"owned":
			return [hood.t("Held"), WHITE]
		"suspended":
			return [hood.t("Suspended"), RED]
		"revoked":
			return [hood.t("Revoked"), RED]
		"blocked":
			return [hood.t("Blocked"), RED]
		"available":
			if bool(info.get("free", false)):
				return [hood.t("Free"), GREEN]
			var price := int(info.get("price", 0))
			return [_money(price), GREEN if _cash() >= price else RED]
	return [hood.t("Locked"), PhoneWindow.DIM]


## Screen 2: the three licences of one job, each with its full name.
func _fill_job(list: VBoxContainer) -> void:
	for info: Dictionary in _licences_of(_job):
		var press := Callable()
		var detail := String(info.get("reason", ""))
		if String(info["state"]) == "available":
			press = _open_licence.bind(String(info["id"]))
			if not info.has("line"):   # a weapon licence's reason says what it lets you buy
				detail = hood.t("Free with your licence point") if bool(info.get("free", false)) else _price_line(info) \
					if _scaled(info) else hood.t("Licence for level %d") % int(info["level"])
		var state: Array = _state_of(info)
		list.add_child(_Row.row(hood.t(String(info["title"])), state[0], state[1], press, hood.t(detail)))


## Screen 3: one licence, with Buy. Its name is the header.
func _fill_licence(list: VBoxContainer) -> void:
	var info := _licence_info(_licence)
	if info.has("line"):
		_fill_gun(list, info)
		return
	list.add_child(_Row.row(hood.t("Job"), _job_name(String(info["job"]))))
	list.add_child(_Row.row(hood.t("Level"), "%d / 3" % int(info["level"])))
	list.add_child(_Row.row(hood.t("Your job level"), str(int(info.get("job_level", 0)))))
	if _scaled(info):
		list.add_child(_Row.row(hood.t("Base price"), _money(int(info.get("base", 0)))))
		list.add_child(_Row.row(hood.t("Your %s job") % _nth(int(info.get("job_order", 1))),
			"x%s" % _mult_text(float(info.get("mult", 1.0)))))
	var price := int(info["price"])
	var free := bool(info.get("free", false))
	list.add_child(_Row.row(hood.t("Price"), hood.t("Free") if free else _money(price),
		GREEN if free or _cash() >= price else RED, Callable(), hood.t("Your free licence point pays for it") if free
			else hood.t("One payment, cash, yours to keep")))
	list.add_child(_Row.row(hood.t("Your cash"), _money(_cash())))
	if String(info["state"]) == "available":
		var label: String = hood.t("Take licence (free point)") if free else hood.t("Buy licence (%s)") % _money(price)
		list.add_child(_Row.action(label, _buy.bind(_licence)))
	_note(list, hood.t("A felony on your record suspends locksmith, high value courier and V.I.P cabbie licences."))
	if bool((_state.get("scaling", {}) as Dictionary).get("on", false)):
		_note(list, hood.t("Each new job costs more: your 2nd job's licences cost x2, your 3rd x3, up to x5, never more than that job's level 3 price."))


## Screen 3 for a weapon licence: what it needs, what takes it away, the price, and Buy.
func _fill_gun(list: VBoxContainer, info: Dictionary) -> void:
	list.add_child(_Row.row(hood.t("Level"), "%d / 3" % int(info.get("level", 1))))
	list.add_child(_Row.row(hood.t("Lets you buy"), hood.t(String(info.get("buys", "")))))
	list.add_child(_Row.row(hood.t("Needs"), hood.t("No felony")))
	var price := int(info.get("price", 0))
	list.add_child(_Row.row(hood.t("Price"), _money(price), GREEN if _cash() >= price else RED, Callable(),
		hood.t("One payment, cash")))
	list.add_child(_Row.row(hood.t("Your cash"), _money(_cash())))
	if String(info.get("state", "")) == "available":
		list.add_child(_Row.action(hood.t("Buy licence (%s)") % _money(price), _buy.bind(String(info.get("id", "")))))
	_note(list, hood.t("A felony takes every weapon licence, and you wait some days before you can buy them again. Nothing else does: gang members can hold them too."))
	_note(list, hood.t("Sold at the bank: stand at the clerk's counter in First Midtown Bank, then buy it here. The Gun Dealer upstairs in the old black market building sells what it covers, every gun with a serial in your name."))
	_note(list, hood.t("A higher licence covers the lower ones. Masks, grenades, trap bombs, drills and lockpicks are never sold in the city."))


## views/serial_papers.gd, or null.
func _papers() -> Object:
	var view: Variant = Engine.get_meta(&"hood_rp_serial_papers") if Engine.has_meta(&"hood_rp_serial_papers") else null
	return view as Object if view is Object and is_instance_valid(view) else null


func _open_papers() -> void:
	_c_mode = "papers"
	_c_status = ""
	_papers().call(&"open")
	_refresh()


## Asked by views/serial_papers.gd: are its screens the ones that show, and draw what shows again.
func papers_shown() -> bool:
	return _c_mode == "papers" and _careers_visible()


func papers_changed() -> void:
	if _c_mode in ["papers", "jobs"] and _careers_visible():
		_refresh()


func _careers_visible() -> bool:
	return _careers_pages.any(func(e: Dictionary) -> bool:
		return is_instance_valid(e["page"]) and (e["page"] as Control).is_visible_in_tree())


func _open_job(job: String) -> void:
	_job = job
	_c_mode = "job"
	_c_status = ""
	_refresh()


func _open_licence(licence: String) -> void:
	_licence = licence
	_c_mode = "licence"
	_c_status = ""
	_refresh()


func _buy(licence: String) -> void:
	_c_status = hood.t("Asking the licence office...")
	if not net.request("licence_buy", {"licence": licence}):
		_c_status = hood.t("Not connected to an RP server.")
	_refresh()


func _jobs() -> Array:
	var jobs: Array = []
	for info: Variant in _state.get("licences", []):
		if info is Dictionary and not jobs.has(String(info.get("job", ""))):
			jobs.append(String(info.get("job", "")))
	return jobs


func _licences_of(job: String) -> Array:
	if job == WEAPONS:
		var weapons: Variant = _state.get("weapons", [])
		return (weapons as Array).filter(func(r) -> bool: return r is Dictionary) if weapons is Array else []
	var rows: Array = []
	for info: Variant in _state.get("licences", []):
		if info is Dictionary and String(info.get("job", "")) == job:
			rows.append(info)
	rows.sort_custom(func(a, b) -> bool: return int(a.get("level", 0)) < int(b.get("level", 0)))
	return rows


func _licence_info(licence: String) -> Dictionary:
	for info: Variant in _licences_of(WEAPONS):
		if String((info as Dictionary).get("id", "")) == licence:
			return info
	for info: Variant in _state.get("licences", []):
		if info is Dictionary and String(info.get("id", "")) == licence:
			return info
	return {}


## A job's own glyph and colour on its row, as the Jobs app shows it (views/jobs_levels.gd look).
func _job_mark(job: String) -> Dictionary:
	if job == WEAPONS:
		return {"glyph": &"pistol"}
	var jobs: Variant = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	if not jobs is Object or not is_instance_valid(jobs):
		return {"glyph": &"jobs"}
	var of: Dictionary = (jobs as Object).call(&"look", job)
	return {"glyph": of["glyph"], "ink": of["colour"]}


func _job_name(job: String) -> String:
	if job == WEAPONS:
		return hood.t("Weapon licences")
	return hood.t(String(JOBS[job])) if JOBS.has(job) else job.capitalize()


## Does this licence cost more than its base (licence_scaling)?
func _scaled(info: Dictionary) -> bool:
	return float(info.get("mult", 1.0)) > 1.0 and int(info.get("base", 0)) > 0


## "Base $400, your 2nd job: $800".
func _price_line(info: Dictionary) -> String:
	return hood.t("Base %s, your %s job: %s") % [_money(int(info.get("base", 0))), _nth(int(info.get("job_order", 1))),
		_money(int(info.get("price", 0)))]


## "2nd job x2" for a job's row, "" for your first job or with scaling off.
func _order_line(rows: Array) -> String:
	if rows.is_empty() or not bool((_state.get("scaling", {}) as Dictionary).get("on", false)):
		return ""
	var info: Dictionary = rows[0]
	var mult := float(info.get("mult", 1.0))
	if mult <= 1.0:
		return ""
	return hood.t("%s job x%s") % [_nth(int(info.get("job_order", 1))), _mult_text(mult)]


func _mult_text(mult: float) -> String:
	return str(int(mult)) if is_equal_approx(mult, roundf(mult)) else "%.1f" % mult


func _nth(n: int) -> String:
	match n:
		1: return hood.t("1st")
		2: return hood.t("2nd")
		3: return hood.t("3rd")
	return hood.t("%dth") % n


## "until 16 Dec" or "for good" (-1).
func _until_text(until: int) -> String:
	if until < 0:
		return hood.t("for good")
	var day: Dictionary = _cdate().unix_dict(until, Time.get_datetime_dict_from_unix_time(until))
	return hood.t("until %d %s") % [int(day.get("day", 1)), MONTHS[clampi(int(day.get("month", 1)) - 1, 0, 11)]]


# ------------------------------------------------------------------ Records

func _build_records(page: VBoxContainer, ui) -> void:
	var entry := _head(page, ui, hood.t("Records"))
	var field := LineEdit.new()
	field.editable = false              # only shows _query: keys come from parts/phone_keys.gd
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.placeholder_text = hood.t("Tap here: name or card number")
	field.context_menu_enabled = false
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_override("font", UIThemeLegacy.font_title())
	field.add_theme_font_size_override("font_size", _Row.TEXT)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	var box: Control = ui.padded(field, _Row.MARGIN, 6, _Row.MARGIN, 4)
	page.add_child(box)
	entry["field"] = field
	entry["field_box"] = box
	entry["list"] = _Row.column(_Row.list(ui, page))
	page.add_child(_Row.back_hint(ui))
	_records_pages.append(entry)
	_show_query()
	_fill_records(entry)


func _open_records(_page: Control, _phone) -> void:
	_r_mode = "search"
	_r_status = ""
	_send_search()
	_refresh()


func _back_records(_page: Control, _phone) -> bool:
	_stop_typing()
	if _r_mode == "confirm":
		_start_revoke(_revoke_job)
		return true
	if _r_mode == "revoke":
		_cancel_revoke()
		return true
	if _r_mode == "part":
		_part = ""
		_r_mode = "record"
		_r_status = ""
		_refresh()
		return true
	if _r_mode != "record":
		return false
	_r_mode = "search"
	_r_status = ""
	_send_search()
	_refresh()
	return true


func _records_visible() -> bool:
	for entry: Dictionary in _records_pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


## The search text changed (a key typed): show it on every phone's box, search after a pause.
func _on_query_changed(text: String) -> void:
	_query = text
	_show_query()
	_search_in = TYPE_PAUSE


func _send_search() -> void:
	_search_in = -1.0
	_refresh_in = SEARCH_REFRESH
	if not _enabled() or not _records_on:
		return
	net.request("records_search", {"text": _query.strip_edges()})


func _on_records_access(data: Variant) -> void:
	var on := data is Dictionary and bool((data as Dictionary).get("on", false))
	if on == _records_on:
		return
	_records_on = on
	if not on:
		_results = []
		_record = {}
		_r_mode = "search"
	_apply_icons()
	_refresh()


func _on_records_suggest(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var before := str(_results) + _r_status
	if not bool(d.get("ok", false)):
		_r_status = String(d.get("reason", ""))
		_results = []
	elif String(d.get("text", "")) == _query.strip_edges().to_lower().left(FIELD_MAX):
		_results = d.get("results", []) if d.get("results") is Array else []
		_r_status = ""
	else:
		return   # an older answer: the field has changed since
	if _r_mode == "search" and str(_results) + _r_status != before:
		_refresh()


func _on_records_record(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool((data as Dictionary).get("ok", false)):
		_r_status = String((data as Dictionary).get("reason", ""))
		hood.ui.toast(_r_status, 2)
	else:
		var was: Dictionary = _record.get("card", {})
		_record = data
		var card: Dictionary = _record.get("card", {})
		var same: bool = String(was.get("number", "")) == String(card.get("number", ""))
		if not same or _r_mode == "search":
			_part = ""
		_r_mode = "part" if _part != "" else "record"   # sent again after a revoke: the same screen
		_r_status = ""
		_stop_typing()
	_refresh()


func _fill_records(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	_clear(list)
	var searching := _enabled() and _records_on and (_r_mode == "search" or _r_mode == "revoke")
	(entry["field_box"] as Control).visible = searching
	if not searching:
		_stop_typing()
	var title: String = hood.t("Records")
	if not net.active:
		_top(entry, title, hood.t("Records work on HOOD RP servers only."))
		return
	if not net.feature_on(FEATURE) or not _records_on:
		_top(entry, title, hood.t("Police only."))
		return
	var say := _r_status
	if _r_mode != "search" and not _record.is_empty():
		var card: Dictionary = _record.get("card", {})
		title = "%s %s" % [card.get("first", ""), card.get("last", "")]
		match _r_mode:
			"revoke":
				title = hood.t("Revoke licences")
				if say == "":
					say = hood.t("Pick a reason, or type one")
				_fill_reasons(list)
			"confirm":
				title = hood.t("Revoke licences")
				_fill_confirm(list)
			"part":
				title = hood.t(String(PARTS.get(_part, "Records")))
				_fill_part(list)
			_:
				_fill_record(list)
		_top(entry, title, say)
		return
	_top(entry, title, say)
	var q := _query.strip_edges()
	if not _results.is_empty():
		list.add_child(_Row.head(hood.t("Around you") if q == "" else hood.t("Pick a person")))
	for r: Variant in _results:
		if not r is Dictionary:
			continue
		var hit: Dictionary = r
		var where: String = hood.t("Away")
		var colour: Color = PhoneWindow.DIM
		var detail := _card_number(String(hit.get("number", "")))
		if bool(hit.get("near", false)):
			where = hood.t("%d m away") % int(hit.get("distance", 0))
			colour = GREEN
		elif bool(hit.get("online", false)):
			where = hood.t("In the city")
			colour = WHITE
		list.add_child(_Row.row(String(hit.get("name", "")), where, colour, _open_record.bind(String(hit.get("number", ""))),
			detail))
	if _results.is_empty() and say == "":
		list.add_child(_Row.para(hood.t("Nobody close by. Type a name") if q == "" else hood.t("No one by that name"),
			PhoneWindow.DIM, true))


func _open_record(number: String) -> void:
	_r_status = hood.t("Looking it up...")
	_part = ""
	if not net.request("records_get", {"number": number}):
		_r_status = hood.t("Not connected to an RP server.")
	_refresh()


## A record: the ID card and the open warrants, then a button per part of the file (PARTS).
func _fill_record(list: VBoxContainer) -> void:
	var card: Dictionary = _record.get("card", {})
	var warrants: Array = _record.get("warrants", [])
	list.add_child(_Row.row(hood.t("Warrants"), str(warrants.size()) if not warrants.is_empty() else hood.t("None"),
		RED if not warrants.is_empty() else WHITE))
	for w: Dictionary in warrants:
		list.add_child(_entry_row(w, WHITE))
	list.add_child(_Row.head(hood.t("ID card")))
	list.add_child(_Row.row(hood.t("Card no."), _card_number(String(card.get("number", "")))))
	list.add_child(_Row.row(hood.t("Born"), String(card.get("born", ""))))
	list.add_child(_Row.row(hood.t("Nationality"), String(card.get("nationality", ""))))
	list.add_child(_Row.row(hood.t("Height"), "%d cm" % int(card.get("height", 0))))
	list.add_child(_Row.row(hood.t("In the city"), hood.t("Yes") if bool(_record.get("online", false)) else hood.t("No")))
	list.add_child(_Row.row(hood.t("Tickets"), str(int(_record.get("tickets", 0)))))
	list.add_child(_Row.row(hood.t("Arrests"), str(int(_record.get("arrests", 0)))))
	list.add_child(_Row.head(hood.t("File")))
	var parts: Array = []
	for part: String in PARTS:
		if not _record.has(part) and part in ["guns", "history"]:
			continue   # gun_markets off, or an older server
		var count := (_record.get(part, []) as Array).size()
		parts.append({"id": part, "title": hood.t(String(PARTS[part])), "press": _open_part.bind(part),
			"parts": [[str(count), RED if part == "felonies" and count > 0 else PhoneWindow.DIM]]})
	list.add_child(_Row.grid(parts, {"columns": 2}))


func _open_part(part: String) -> void:
	_part = part
	_r_mode = "part"
	_r_status = ""
	_refresh()


## One part of the file. Guns: the ones this person bought legally, by serial (server modules/gun_markets.gd).
func _fill_part(list: VBoxContainer) -> void:
	var rows: Array = (_record.get(_part, []) as Array).filter(func(r: Variant) -> bool: return r is Dictionary)
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("None"), PhoneWindow.DIM))
	for r: Dictionary in rows:
		match _part:
			"licences":
				list.add_child(_licence_line(r))
			"guns":
				var state := String(r.get("state", "registered"))
				list.add_child(_Row.row(String(r.get("name", "")), hood.t("Serial %d") % int(r.get("serial", 0)), WHITE, Callable(),
					hood.t(state.left(1).to_upper() + state.substr(1)) if state != "registered" else ""))
			"history":
				var cleared := bool(r.get("cleared", false))
				list.add_child(_entry_row(r, PhoneWindow.DIM if cleared else WHITE, hood.t(String(r.get("kind", "")).capitalize()),
					_date(int(r.get("at", 0))) + (", " + hood.t("cleared") if cleared else "")))
			_:
				list.add_child(_entry_row(r, WHITE))
	if _part == "licences":
		_revoke_rows(list)


## A licence on somebody's file, with its full name.
func _licence_line(l: Dictionary) -> Control:
	var title := String(l.get("title", ""))
	match String(l.get("state", "")):
		"suspended":
			return _Row.row(title, hood.t("Suspended"), RED)
		"revoked":
			var detail := _until_text(int(l["revoked_until"])) if int(l.get("revoked_until", 0)) != 0 else ""
			var by := String(l.get("revoked_by", ""))
			if detail != "" and by != "":
				detail += ", " + hood.t("by %s") % by
			return _Row.row(title, hood.t("Revoked"), RED, Callable(), detail)
	return _Row.row(title, hood.t("Held"), WHITE)


## The revoke part of the licences: why not (dim), or a button per job this officer may revoke.
func _revoke_rows(list: VBoxContainer) -> void:
	var rev: Variant = _record.get("revoke")
	if not rev is Dictionary or (rev as Dictionary).is_empty():
		return
	var r: Dictionary = rev
	list.add_child(_Row.head(hood.t("Revoke")))
	if String(r.get("why", "")) != "":
		_note(list, hood.t(String(r["why"])))
	if not bool(r.get("can", false)):
		return
	for job: Variant in r.get("jobs", []):
		list.add_child(_Row.action(hood.t("Revoke %s licences") % _job_name(String(job)), _start_revoke.bind(String(job)), RED))


func _start_revoke(job: String) -> void:
	_revoke_job = job
	_reason = ""
	_r_mode = "revoke"
	_r_status = ""
	_refresh()
	_show_query()


## Reasons to pick: the presets, the typed one, and Cancel.
func _fill_reasons(list: VBoxContainer) -> void:
	var typed := _reason.strip_edges()
	if typed != "":
		list.add_child(_Row.action(typed, _pick_reason.bind(typed)))
	var entries: Array = []
	for reason: String in REVOKE_REASONS:
		entries.append({"title": hood.t(reason), "press": _pick_reason.bind(reason)})
	list.add_child(_Row.grid(entries, {"columns": 2}))
	list.add_child(_Row.action(hood.t("Cancel"), _cancel_revoke))


func _pick_reason(reason: String) -> void:
	_stop_typing()
	_reason = reason.strip_edges().left(REASON_MAX)
	_r_mode = "confirm"
	_r_status = ""
	_refresh()


## The last step: who, which licences, how long, why. Revoke or Cancel.
func _fill_confirm(list: VBoxContainer) -> void:
	var card: Dictionary = _record.get("card", {})
	var rev: Dictionary = _record.get("revoke", {}) if _record.get("revoke") is Dictionary else {}
	var how: String = hood.t("For good (a second revoke)") if bool(rev.get("for_good", false)) \
		else hood.t("%d days") % int(rev.get("days", 7))
	list.add_child(_Row.row(hood.t("Name"), "%s %s" % [card.get("first", ""), card.get("last", "")]))
	list.add_child(_Row.row(hood.t("Licences"), _job_name(_revoke_job)))
	list.add_child(_Row.row(hood.t("How long"), how))
	list.add_child(_Row.row(hood.t("Reason"), _reason))
	list.add_child(_Row.action(hood.t("Revoke"), _send_revoke, RED))
	list.add_child(_Row.action(hood.t("Cancel"), _cancel_revoke))
	_note(list, hood.t("Logged with your name. The licences work again when the time is up."))


func _send_revoke() -> void:
	var card: Dictionary = _record.get("card", {})
	_r_status = hood.t("Sending...")
	if not net.request("licence_revoke", {"number": String(card.get("number", "")), "job": _revoke_job,
			"reason": _reason}):
		_r_status = hood.t("Not connected to an RP server.")
	_refresh()


func _cancel_revoke() -> void:
	_stop_typing()
	_r_mode = "part" if _part != "" else "record"
	_r_status = ""
	_refresh()


## licence_revoke_result {ok, reason}: a toast; on ok the server also sends the record again.
func _on_revoke_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	var reason := String((data as Dictionary).get("reason", ""))
	hood.ui.toast(reason, 1 if ok else 2)
	_r_mode = "part" if _part != "" else "record"
	_r_status = reason
	_refresh()


## One entry of a file: what, its amount or `state` on the right, and `when`, the amount and who under it.
func _entry_row(e: Dictionary, colour: Color, state := "", when := "") -> Control:
	var text := String(e.get("text", ""))
	if text == "":
		text = hood.t("No details")
	var amount := _money(int(e["amount"])) if int(e.get("amount", 0)) > 0 else ""
	var under: PackedStringArray = []
	if when != "":
		under.append(when)
	if state != "" and amount != "":
		under.append(amount)
	if String(e.get("by", "")) != "":
		under.append(hood.t("by %s") % String(e["by"]))
	return _Row.row(text, state if state != "" else amount, colour, Callable(), ", ".join(under))


# ------------------------------------------------------------------ shared drawing

func _note(list: VBoxContainer, text: String) -> void:
	list.add_child(_Row.para(text, PhoneWindow.DIM))


## The local player's pocket cash (game_state.gd `cash_count`).
func _cash() -> int:
	return GameState.cash_count()


func _money(amount: int) -> String:
	return "$%d" % amount


## "HC12345678" -> "HC 1234 5678", as on the ID card.
func _card_number(number: String) -> String:
	if number.length() == 10 and number.begins_with("HC"):
		return "HC %s %s" % [number.substr(2, 4), number.substr(6, 4)]
	return number


## Unix time -> "2026-12-07" (real date; records are kept in real time).
func _date(unix: int) -> String:
	return _cdate().unix_day(unix, Time.get_date_string_from_unix_time(unix)) if unix > 0 else "?"


# ------------------------------------------------------------------ typing

func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


## Typing into the search box on `page` (typing stops by itself once that page is off screen).
func _start_typing(page: Control) -> void:
	if not (_enabled() and _records_on and (_r_mode == "search" or _r_mode == "revoke")):
		return
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		_r_status = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_refresh()
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, _search_key, page)
	_show_query()


func _stop_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if another screen is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_show_query()


## One key typed: Enter searches now and stops typing, Esc stops typing, the rest edits the search text.
func _search_key(event: InputEventKey) -> void:
	var keys = _keys()
	if keys == null or not is_instance_valid(keys) or (_r_mode != "search" and _r_mode != "revoke"):
		_stop_typing()
		return
	if _r_mode == "revoke":
		match event.keycode:
			KEY_ESCAPE:
				_stop_typing()
			KEY_ENTER, KEY_KP_ENTER:
				_stop_typing()
				if _reason.strip_edges() != "":
					_pick_reason(_reason)
			_:
				var said: String = keys.edit(_reason, event, REASON_MAX)
				if said != _reason:
					_reason = said
					_show_query()
					_refresh()
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_stop_typing()
			_send_search()
			return
	var typed: String = keys.edit(_query, event, FIELD_MAX)
	if typed != _query:
		_on_query_changed(typed)


## Write the search text into every built box: a "_" caret and a brighter outline while typing.
func _show_query() -> void:
	var typing := _typing()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PhoneWindow.BG
	sb.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	sb.set_border_width_all(_Row.BORDER)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	for entry: Dictionary in _records_pages:
		var found: Variant = entry.get("field")
		if found == null or not is_instance_valid(found):
			continue
		var field: LineEdit = found
		var reason_mode := _r_mode == "revoke"
		field.placeholder_text = hood.t("Tap here: type a reason") if reason_mode \
			else hood.t("Tap here: name or card number")
		field.text = (_reason if reason_mode else _query) + ("_" if typing else "")
		for state: String in ["normal", "focus", "read_only"]:
			field.add_theme_stylebox_override(state, sb)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
