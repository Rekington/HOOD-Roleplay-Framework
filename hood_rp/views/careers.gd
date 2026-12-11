extends Node
## Careers and Records on the in-game phone (feature switch `careers`). Drawn like the Leases app, with the phone's
## own list rows (phone_row.gd) and contact-file lines (phone_window.gd `_make_id_line`). The server checks
## everything (hood_rp_server modules/careers.gd); this only asks and shows.
##
## Careers (everyone): since v0.2.104 a section of the Services app (views/stats.gd), not an app of its own. Services
## gives it a box with `embed(box, ui)`, opens it with `open_careers()` and steps Back through `careers_back()`.
##   1. Your career: your record in one row, your free licence point (a new character's first level 1 licence costs
##      nothing: FREE chips), then one row per legal job with the licence you hold and the next one.
##   2. One job: its three licences: HELD, SUSPENDED (a felony), the price (green if your cash covers it), LOCKED or
##      BLOCKED, each with why.
##   3. One licence: what it is, the price, your cash, and Buy.
## Records (`hood_rp_records`, police only; the server says who with `records_access`):
##   1. Search: a text box (a LineEdit styled like the phone, for its look only) with live suggestions from the
##      server: players near you first, then online, then everyone. Empty: the players around you.
##   2. A record: ID card fields, licences, felonies, warrants, tickets, arrests, and the latest entries.
##   3. Revoke (2026-12-09, switch `licence_revoke`): when the server's `revoke` block says this officer may, a REVOKE
##      button under the licences; then a reason (presets, or typed in the same box as the search), then a confirm.
## Licence pricing per job (switch `licence_scaling`): a job row says "2nd job x2", a licence file shows the base
## price and what your Nth job pays. A revoked licence shows REVOKED with the date it ends.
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
## Job names and glyphs (phone GlyphIcon names). A job not listed shows its id and JOB_FALLBACK_GLYPH.
const JOBS := {
	"courier": {"name": "Courier", "glyph": &"truck"},
	"scrap": {"name": "Electrician", "glyph": &"wrench"},
	"trash": {"name": "Trash Collector", "glyph": &"trash"},
	"locksmith": {"name": "Locksmith", "glyph": &"lock"},
	"taxi": {"name": "Cabbie", "glyph": &"taxi"},
}
const JOB_FALLBACK_GLYPH := &"jobs"
## The legal weapon licences (careers_state `weapons`: Pistol, Shotgun, Rifle, 2026-12-11), shown like a job of their
## own under the jobs. The illegal ones (Explosives, Terror, Safecracking) are in the Dark web, never here.
const WEAPONS := "weapons"
const GUN_GLYPH := &"pistol"
## Chips, as in the Leases app.
const CHIP_HELD := Color(0.93, 0.92, 0.86)
const CHIP_AFFORD := Color(0.36, 0.86, 0.46)
const CHIP_SHORT := Color(0.86, 0.33, 0.30)
const CHIP_PRICE := Color(0.98, 0.80, 0.16)
const CHIP_GREY := Color(0.45, 0.45, 0.42)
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
var _careers_pages: Array[Dictionary] = []   # {page, ui, list, status, title}
var _records_pages: Array[Dictionary] = []   # {page, ui, list, status, title, field, field_box}
var _icons := {}                             # app id -> [icon buttons on built phones]

# careers
var _state := {}                # the last careers_state
var _c_status := ""
var _c_mode := "jobs"           # "jobs", "job" or "licence"
var _job := ""
var _licence := ""

# records
var _records_on := false        # the server says this player is police
var _r_status := ""
var _r_mode := "search"         # "search", "record", "revoke" (picking a reason) or "confirm"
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

## Draw the Careers screens into `box` (a column of the Services page): title, status line and list, no back hint.
func embed(box: VBoxContainer, ui) -> void:
	var entry := _head(box, ui, "CAREERS")
	entry["list"] = _Row.list(ui, box)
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


## The header every page gets: the app's title, then the white status line under it.
func _head(page: VBoxContainer, ui, text: String) -> Dictionary:
	var title: Control = ui.title(text)
	page.add_child(title)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	return {"page": page, "ui": ui, "status": status, "title": title.get_child(0)}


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
	if _c_mode == "licence":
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
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "CAREERS"
	if not net.active:
		status.text = hood.t("Careers work on HOOD RP servers only.")
		return
	if not net.feature_on(FEATURE):
		status.text = hood.t("Careers are switched off on this server.")
		return
	if _state.is_empty():
		status.text = _c_status if _c_status != "" else hood.t("Asking the licence office...")
		return
	match _c_mode:
		"job":
			(entry["title"] as Label).text = _job_name(_job).to_upper()
			status.text = _c_status if _c_status != "" else hood.t("Pick a licence.")
			_fill_job(entry)
		"licence":
			status.text = _c_status if _c_status != "" else hood.t("File.")
			_fill_licence(entry)
		_:
			status.text = _c_status if _c_status != "" else hood.t("Your career. Pick a job.")
			_fill_jobs(entry)


## Screen 1: the record in one row, then one row per job.
func _fill_jobs(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var rec: Dictionary = _state.get("record", {})
	var felony := bool(_state.get("felony", false))
	var bits: PackedStringArray = []
	for key: String in ["felonies", "warrants", "arrests", "tickets"]:
		if int(rec.get(key, 0)) > 0:
			bits.append("%d %s" % [int(rec[key]), hood.t(key)])
	list.add_child(_Row.make(ui, &"person", hood.t("Your record"),
		", ".join(bits) if not bits.is_empty() else hood.t("Nothing on file."),
		hood.t("FELONY") if felony else hood.t("CLEAN"), CHIP_SHORT if felony else CHIP_AFFORD, Callable()))
	var points := int(_state.get("points", 0))
	if points > 0:
		list.add_child(_Row.make(ui, &"star", hood.t("Free licence point"),
			hood.t("Your first job is on us: any level 1 licence"), "%d %s" % [points, hood.t("FREE")], CHIP_AFFORD,
			Callable()))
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
		var sub: String = hood.t("Licence %d of 3, job level %d") % [held, level]
		var order_line := _order_line(rows)
		if order_line != "":
			sub += ", " + order_line
		var chip: String = hood.t("ALL")
		var colour := CHIP_HELD
		if not next.is_empty():
			match String(next["state"]):
				"available":
					chip = hood.t("FREE") if bool(next.get("free", false)) else _money(int(next["price"]))
					colour = CHIP_AFFORD if bool(next.get("free", false)) or _cash() >= int(next["price"]) 							else CHIP_SHORT
				"blocked":
					chip = hood.t("BLOCKED")
					colour = CHIP_SHORT
				_:
					chip = hood.t("LOCKED")
					colour = CHIP_GREY
		if not rows.is_empty() and int(rows[0].get("until", 0)) != 0:
			chip = hood.t("REVOKED")
			colour = CHIP_SHORT
			sub = hood.t("Revoked %s") % _until_text(int(rows[0]["until"]))
		var title := _job_name(job) if held == 0 else String(rows[held - 1]["title"])
		list.add_child(_Row.make(ui, _job_glyph(job), title, sub, chip, colour, _open_job.bind(job)))
	_gun_row(ui, list)


## The weapon licences row under the jobs: the highest held, and the next one's price (or HELD, REVOKED, BLOCKED,
## LOCKED); it opens the three legal levels.
func _gun_row(ui, list: VBoxContainer) -> void:
	var rows := _licences_of(WEAPONS)
	if rows.is_empty():
		return
	var held := 0
	var title: String = hood.t("Weapon licences")
	var next := {}
	var revoked := false
	for info: Dictionary in rows:
		match String(info.get("state", "")):
			"owned":
				held = maxi(held, int(info.get("level", 0)))
				title = String(info.get("title", title))
			"revoked":
				revoked = true
			_:
				if next.is_empty():
					next = info
	var sub: String = hood.t("Level %d of 3") % held
	var chip: String = hood.t("ALL")
	var colour := CHIP_HELD
	if revoked:
		chip = hood.t("REVOKED")
		colour = CHIP_SHORT
		sub = hood.t(String(rows[0].get("reason", "")))
	elif not next.is_empty():
		match String(next.get("state", "")):
			"available":
				chip = _money(int(next.get("price", 0)))
				colour = CHIP_AFFORD if _cash() >= int(next.get("price", 0)) else CHIP_SHORT
			"blocked":
				chip = hood.t("BLOCKED")
				colour = CHIP_SHORT
				sub = hood.t(String(next.get("reason", "")))
			_:
				chip = hood.t("LOCKED")
				colour = CHIP_GREY
	list.add_child(_Row.make(ui, GUN_GLYPH, title, sub, chip, colour, _open_job.bind(WEAPONS)))


## Screen 2: the three licences of one job.
func _fill_job(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	for info: Dictionary in _licences_of(_job):
		var chip := ""
		var colour := CHIP_GREY
		var press := Callable()
		var sub := String(info.get("reason", ""))
		match String(info["state"]):
			"owned":
				chip = hood.t("HELD")
				colour = CHIP_HELD
			"suspended":
				chip = hood.t("SUSPENDED")
				colour = CHIP_SHORT
			"revoked":
				chip = hood.t("REVOKED")
				colour = CHIP_SHORT
			"available":
				var free := bool(info.get("free", false))
				chip = hood.t("FREE") if free else _money(int(info["price"]))
				colour = CHIP_AFFORD if free or _cash() >= int(info["price"]) else CHIP_SHORT
				sub = hood.t("Free with your licence point") if free else _price_line(info) if _scaled(info) 						else hood.t("Licence for level %d") % int(info["level"])
				if info.has("line"):   # a weapon licence: what it lets you buy
					sub = String(info.get("reason", ""))
				press = _open_licence.bind(String(info["id"]))
			"blocked":
				chip = hood.t("BLOCKED")
				colour = CHIP_SHORT
			_:
				chip = hood.t("LOCKED")
		list.add_child(_Row.make(ui, _job_glyph(_job), String(info["title"]), hood.t(sub), chip, colour, press))


## Screen 3: one licence, laid out like the phone's contact file, with Buy.
func _fill_licence(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var info := _licence_info(_licence)
	if info.is_empty():
		_c_mode = "job"
		_fill_job(entry)
		return
	if info.has("line"):
		_fill_gun(entry, info)
		return
	_file_title(phone, list, String(info["title"]))
	list.add_child(phone._make_id_line(hood.t("Job"), _job_name(String(info["job"]))))
	list.add_child(phone._make_id_line(hood.t("Level"), "%d / 3" % int(info["level"])))
	list.add_child(phone._make_id_line(hood.t("Your job level"), str(int(info.get("job_level", 0)))))
	if _scaled(info):
		list.add_child(phone._make_id_line(hood.t("Base price"), _money(int(info.get("base", 0)))))
		list.add_child(phone._make_id_line(hood.t("Your %s job") % _nth(int(info.get("job_order", 1))),
			"x%s" % _mult_text(float(info.get("mult", 1.0)))))
	var price := int(info["price"])
	var free := bool(info.get("free", false))
	var price_l: Label = phone._mono_label(hood.t("FREE") if free else _money(price), 22,
			CHIP_AFFORD if free or _cash() >= price else CHIP_SHORT)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(phone._padded(price_l, 0, 8, 0, 0))
	var per: Label = phone._mono_label(hood.t("your free licence point pays for it") if free
			else hood.t("one payment, cash, yours to keep"), 11, PhoneWindow.DIM)
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(per)
	list.add_child(phone._make_id_line(hood.t("Your cash"), _money(_cash())))
	if String(info["state"]) == "available":
		var label: String = hood.t("Take licence (free point)") if free else hood.t("Buy licence (%s)") % _money(price)
		list.add_child(ui.button(label, _buy.bind(_licence)))
	_note(phone, list, hood.t("A felony on your record suspends locksmith, high value courier and V.I.P cabbie licences."))
	if bool((_state.get("scaling", {}) as Dictionary).get("on", false)):
		_note(phone, list, hood.t("Each new job costs more: your 2nd job's licences cost x2, your 3rd x3, up to x5, never more than that job's level 3 price."))


## Screen 3 for the gun licence: what it needs, what takes it away, the price, and Buy.
func _fill_gun(entry: Dictionary, info: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	_file_title(phone, list, hood.t(String(info.get("title", "Weapon licence"))))
	list.add_child(phone._make_id_line(hood.t("Level"), "%d / 3" % int(info.get("level", 1))))
	list.add_child(phone._make_id_line(hood.t("Lets you buy"), hood.t(String(info.get("buys", "")))))
	list.add_child(phone._make_id_line(hood.t("Needs"), hood.t("a clean record, no gang")))
	var price := int(info.get("price", 0))
	var price_l: Label = phone._mono_label(_money(price), 22, CHIP_AFFORD if _cash() >= price else CHIP_SHORT)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(phone._padded(price_l, 0, 8, 0, 0))
	var per: Label = phone._mono_label(hood.t("one payment, cash"), 11, PhoneWindow.DIM)
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(per)
	list.add_child(phone._make_id_line(hood.t("Your cash"), _money(_cash())))
	if String(info.get("state", "")) == "available":
		list.add_child(ui.button(hood.t("Buy licence (%s)") % _money(price), _buy.bind(String(info.get("id", "")))))
	_note(phone, list, hood.t("No tickets, warrants, arrests or felonies ever, and never in a gang. An arrest, a felony or joining a gang revokes every weapon licence for good."))
	_note(phone, list, hood.t("Sold at the bank: stand at the clerk's counter in First Midtown Bank, then buy it here. The Gun Dealer upstairs in the old black market building sells what it covers, every gun with a serial in your name."))
	_note(phone, list, hood.t("A higher licence covers the lower ones. Masks, grenades, trap bombs, drills and lockpicks are never sold in the city."))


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


func _job_name(job: String) -> String:
	if job == WEAPONS:
		return hood.t("Weapon licences")
	return hood.t(String(JOBS[job]["name"])) if JOBS.has(job) else job.capitalize()


func _job_glyph(job: String) -> StringName:
	if job == WEAPONS:
		return GUN_GLYPH
	return StringName(JOBS[job]["glyph"]) if JOBS.has(job) else JOB_FALLBACK_GLYPH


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
	var day: Dictionary = Time.get_datetime_dict_from_unix_time(until)
	return hood.t("until %d %s") % [int(day.get("day", 1)), MONTHS[clampi(int(day.get("month", 1)) - 1, 0, 11)]]


# ------------------------------------------------------------------ Records

func _build_records(page: VBoxContainer, ui) -> void:
	var entry := _head(page, ui, "RECORDS")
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
	field.add_theme_font_size_override("font_size", 15)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	var box: Control = ui.padded(field, 10, 0, 10, 4)
	page.add_child(box)
	entry["field"] = field
	entry["field_box"] = box
	entry["list"] = _Row.list(ui, page)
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
	if _r_mode == "revoke" or _r_mode == "confirm":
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
	if not bool(d.get("ok", false)):
		_r_status = String(d.get("reason", ""))
		_results = []
	elif String(d.get("text", "")) == _query.strip_edges().to_lower().left(FIELD_MAX):
		_results = d.get("results", []) if d.get("results") is Array else []
		_r_status = ""
	else:
		return   # an older answer: the field has changed since
	if _r_mode == "search":
		_refresh()


func _on_records_record(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool((data as Dictionary).get("ok", false)):
		_r_status = String((data as Dictionary).get("reason", ""))
		hood.ui.toast(_r_status, 2)
	else:
		_record = data
		_r_mode = "record"
		_r_status = ""
		_stop_typing()
	_refresh()


func _fill_records(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	_clear(list)
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "RECORDS"
	var searching := _enabled() and _records_on and (_r_mode == "search" or _r_mode == "revoke")
	(entry["field_box"] as Control).visible = searching
	if not searching:
		_stop_typing()
	if not net.active:
		status.text = hood.t("Records work on HOOD RP servers only.")
		return
	if not net.feature_on(FEATURE) or not _records_on:
		status.text = hood.t("Police only.")
		return
	if _r_mode == "record" and not _record.is_empty():
		status.text = _r_status if _r_status != "" else hood.t("File.")
		_fill_record(entry)
		return
	if _r_mode == "revoke" and not _record.is_empty():
		status.text = _r_status if _r_status != "" else hood.t("Why? Pick a reason or tap the box and type one.")
		_fill_reasons(entry)
		return
	if _r_mode == "confirm" and not _record.is_empty():
		status.text = _r_status if _r_status != "" else hood.t("Sure?")
		_fill_confirm(entry)
		return
	var q := _query.strip_edges()
	if _r_status != "":
		status.text = _r_status
	elif q == "":
		status.text = hood.t("People around you. Type a name to search.")
	else:
		status.text = hood.t("Pick a person.")
	var ui = entry["ui"]
	for r: Variant in _results:
		if not r is Dictionary:
			continue
		var hit: Dictionary = r
		var sub := ""
		var chip := ""
		var colour := CHIP_GREY
		if bool(hit.get("near", false)):
			sub = hood.t("Nearby, %d m") % int(hit.get("distance", 0))
			chip = hood.t("NEAR")
			colour = CHIP_AFFORD
		elif bool(hit.get("online", false)):
			sub = hood.t("In the city")
			chip = hood.t("ONLINE")
			colour = CHIP_HELD
		else:
			sub = hood.t("Not in the city")
			chip = hood.t("AWAY")
		sub = "%s, %s" % [_card_number(String(hit.get("number", ""))), sub]
		list.add_child(_Row.make(ui, &"person", String(hit.get("name", "")), sub, chip, colour,
			_open_record.bind(String(hit.get("number", "")))))
	if _results.is_empty():
		var none: Label = ui.label(hood.t("Nobody close by.") if q == "" else hood.t("No one by that name."), 14, true)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(none)


func _open_record(number: String) -> void:
	_r_status = hood.t("Looking it up...")
	if not net.request("records_get", {"number": number}):
		_r_status = hood.t("Not connected to an RP server.")
	_refresh()


## A record, laid out like the phone's contact file: the ID card, then licences, felonies, warrants and history.
func _fill_record(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var card: Dictionary = _record.get("card", {})
	_file_title(phone, list, "%s %s" % [card.get("first", ""), card.get("last", "")])
	list.add_child(phone._make_id_line(hood.t("Card no."), _card_number(String(card.get("number", "")))))
	list.add_child(phone._make_id_line(hood.t("Born"), String(card.get("born", ""))))
	list.add_child(phone._make_id_line(hood.t("Nationality"), String(card.get("nationality", ""))))
	list.add_child(phone._make_id_line(hood.t("Height"), "%d cm" % int(card.get("height", 0))))
	list.add_child(phone._make_id_line(hood.t("In the city"), hood.t("Yes") if bool(_record.get("online", false)) else hood.t("No")))
	list.add_child(phone._make_id_line(hood.t("Tickets"), str(int(_record.get("tickets", 0)))))
	list.add_child(phone._make_id_line(hood.t("Arrests"), str(int(_record.get("arrests", 0)))))
	var warrants: Array = _record.get("warrants", [])
	var felonies: Array = _record.get("felonies", [])
	_section(phone, list, hood.t("WARRANTS"), CHIP_SHORT if not warrants.is_empty() else PhoneWindow.DIM)
	if warrants.is_empty():
		_line(phone, list, hood.t("None."), PhoneWindow.DIM)
	for w: Dictionary in warrants:
		_line(phone, list, "- " + _entry_text(w), PhoneWindow.FG)
	_section(phone, list, hood.t("FELONIES"), CHIP_SHORT if not felonies.is_empty() else PhoneWindow.DIM)
	if felonies.is_empty():
		_line(phone, list, hood.t("None."), PhoneWindow.DIM)
	for f: Dictionary in felonies:
		_line(phone, list, "- " + _entry_text(f), PhoneWindow.FG)
	_section(phone, list, hood.t("LICENCES"), CHIP_HELD)
	var licences: Array = _record.get("licences", [])
	if licences.is_empty():
		_line(phone, list, hood.t("None."), PhoneWindow.DIM)
	for l: Dictionary in licences:
		var suspended := String(l.get("state", "")) == "suspended"
		var revoked := String(l.get("state", "")) == "revoked"
		var note := ""
		if suspended:
			note = hood.t(" (suspended)")
		elif revoked and int(l.get("revoked_until", 0)) != 0:
			note = " (%s %s%s)" % [hood.t("revoked"), _until_text(int(l["revoked_until"])),
				", " + String(l.get("revoked_by", "")) if String(l.get("revoked_by", "")) != "" else ""]
		elif revoked:
			note = hood.t(" (revoked)")
		_line(phone, list, "- %s%s" % [l.get("title", ""), note], CHIP_SHORT if suspended or revoked else PhoneWindow.FG)
	_revoke_rows(ui, phone, list)
	_registered_guns(phone, list)
	var history: Array = _record.get("history", [])
	if not history.is_empty():
		_section(phone, list, hood.t("LATEST"), CHIP_PRICE)
		for h: Dictionary in history:
			_line(phone, list, "%s %s: %s%s" % [_date(int(h.get("at", 0))), hood.t(String(h.get("kind", ""))).to_upper(),
				_entry_text(h), hood.t(" (cleared)") if bool(h.get("cleared", false)) else ""],
				PhoneWindow.DIM if bool(h.get("cleared", false)) else PhoneWindow.FG)


## REGISTERED GUNS: the guns this person bought legally, by serial (server modules/gun_markets.gd, record "guns").
## Nothing shown when the server sends no "guns" (gun_markets off or an older server).
func _registered_guns(phone, list: VBoxContainer) -> void:
	if not _record.has("guns"):
		return
	var guns: Array = _record.get("guns", [])
	_section(phone, list, hood.t("REGISTERED GUNS"), CHIP_HELD if not guns.is_empty() else PhoneWindow.DIM)
	if guns.is_empty():
		_line(phone, list, hood.t("None."), PhoneWindow.DIM)
	for g: Variant in guns:
		if g is Dictionary:
			_line(phone, list, "- %s, serial %d" % [String((g as Dictionary).get("name", "")),
				int((g as Dictionary).get("serial", 0))], PhoneWindow.FG)


## The REVOKE part of a record: why not (dim), or a button per job this officer may revoke.
func _revoke_rows(ui, phone, list: VBoxContainer) -> void:
	var rev: Variant = _record.get("revoke")
	if not rev is Dictionary or (rev as Dictionary).is_empty():
		return
	var r: Dictionary = rev
	_section(phone, list, hood.t("REVOKE"), CHIP_SHORT if bool(r.get("can", false)) else PhoneWindow.DIM)
	if String(r.get("why", "")) != "":
		_line(phone, list, hood.t(String(r["why"])), PhoneWindow.DIM)
	if not bool(r.get("can", false)):
		return
	for job: Variant in r.get("jobs", []):
		list.add_child(ui.button(hood.t("Revoke %s licences") % _job_name(String(job)).to_lower(),
			_start_revoke.bind(String(job))))


func _start_revoke(job: String) -> void:
	_revoke_job = job
	_reason = ""
	_r_mode = "revoke"
	_r_status = ""
	_refresh()
	_show_query()


## Reasons to pick: the presets, the typed one, and Cancel.
func _fill_reasons(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	for reason: String in REVOKE_REASONS:
		list.add_child(_Row.make(ui, &"lock", hood.t(reason), hood.t("Pick this reason"), hood.t("PICK"), CHIP_PRICE,
			_pick_reason.bind(reason)))
	if _reason.strip_edges() != "":
		list.add_child(_Row.make(ui, &"lock", _reason.strip_edges(), hood.t("Your own reason"), hood.t("PICK"),
			CHIP_PRICE, _pick_reason.bind(_reason.strip_edges())))
	list.add_child(ui.button(hood.t("Cancel"), _cancel_revoke))


func _pick_reason(reason: String) -> void:
	_stop_typing()
	_reason = reason.strip_edges().left(REASON_MAX)
	_r_mode = "confirm"
	_r_status = ""
	_refresh()


## The last step: who, which licences, how long, why. Revoke or Cancel.
func _fill_confirm(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var card: Dictionary = _record.get("card", {})
	var rev: Dictionary = _record.get("revoke", {}) if _record.get("revoke") is Dictionary else {}
	var how: String = hood.t("for good (a second revoke)") if bool(rev.get("for_good", false)) \
		else hood.t("for %d days") % int(rev.get("days", 7))
	_file_title(phone, list, "%s %s" % [card.get("first", ""), card.get("last", "")])
	list.add_child(phone._make_id_line(hood.t("Licences"), _job_name(_revoke_job)))
	list.add_child(phone._make_id_line(hood.t("How long"), how))
	list.add_child(phone._make_id_line(hood.t("Reason"), _reason))
	list.add_child(ui.button(hood.t("Revoke"), _send_revoke))
	list.add_child(ui.button(hood.t("Cancel"), _cancel_revoke))
	_note(phone, list, hood.t("Logged with your name. The licences work again when the time is up."))


func _send_revoke() -> void:
	var card: Dictionary = _record.get("card", {})
	_r_status = hood.t("Sending...")
	if not net.request("licence_revoke", {"number": String(card.get("number", "")), "job": _revoke_job,
			"reason": _reason}):
		_r_status = hood.t("Not connected to an RP server.")
	_refresh()


func _cancel_revoke() -> void:
	_stop_typing()
	_r_mode = "record"
	_r_status = ""
	_refresh()


## licence_revoke_result {ok, reason}: a toast; on ok the server also sends the record again.
func _on_revoke_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	var reason := String((data as Dictionary).get("reason", ""))
	hood.ui.toast(reason, 1 if ok else 2)
	_r_mode = "record"
	_r_status = reason
	_refresh()


func _entry_text(e: Dictionary) -> String:
	var text := String(e.get("text", ""))
	if text == "":
		text = hood.t("no details")
	if int(e.get("amount", 0)) > 0:
		text += " (%s)" % _money(int(e["amount"]))
	if String(e.get("by", "")) != "":
		text += ", " + hood.t("by %s") % String(e["by"])
	return text


# ------------------------------------------------------------------ shared drawing

func _file_title(phone, list: VBoxContainer, text: String) -> void:
	var name_l: Label = phone._mono_label(text.to_upper(), 16, PhoneWindow.FG)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_child(name_l)
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	list.add_child(rule)


func _section(phone, list: VBoxContainer, heading: String, colour: Color) -> void:
	list.add_child(phone._padded(phone._mono_label(heading, 13, colour), 0, 10, 0, 2))


func _line(phone, list: VBoxContainer, text: String, colour: Color) -> void:
	var l: Label = phone._mono_label(text, 12, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_child(l)


func _note(phone, list: VBoxContainer, text: String) -> void:
	var note: Label = phone._mono_label(text, 11, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(phone._padded(note, 0, 8, 0, 0))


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
	return Time.get_date_string_from_unix_time(unix) if unix > 0 else "?"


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
	sb.set_border_width_all(1)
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
