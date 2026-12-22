extends Node
## Quick search on the phone (J55): one list of every app, page and action this player can open right now, filtered as
## you type, the last used ones on top. MIT License, Copyright (c) 2026 Rekington. Docs: docs/phone_kit.md.
##
## Opened by Search on the bottom bar (views/phone_frame.gd) or by its key (F6, parts/binds.gd "phone_search"), which
## takes the phone out first if it is away. Typing needs no tap: the keyboard writes into the box at once. Up and Down
## pick a row, Enter opens it, Esc goes back. On a controller the rows are buttons like any other.
##
## The list is made anew each time the search opens. Apps come from the phone's own layout (phone_layout.gd can_open:
## shown, not locked, its feature on, never an illegal app on a police phone). Pages and actions come from sources:
##   Engine.get_meta(&"hood_rp_phone_search").add_source("my_view", func() -> Array: return [...])
## each row: {id, title, go: func(phone), app (the app it lives in: the row is left out when that app can't be opened),
## words (extra words to find it by, optional)}. A source gives only what is there right now. The apps that are not
## converted yet have their rows in _old_apps below: move them into the app's own file when you convert it.
##
## The search is a page of its own over the phone's pages: they stay as they were under it, so Back returns to exactly
## the screen the player left. While it is up the phone's `_page` is PAGE and the game's Back asks our on_back.

const META := &"hood_rp_phone_search"
const APP := "hood_rp_search"
const PAGE := &"mod:hood_rp_search"
const KEY := "phone_search"
const FILE := "user://hood_mods/hood_rp/phone_recent.json"
const RECENT_MAX := 5
const QUERY_MAX := 30
const CONTACTS := "hood_rp_contacts"
const SERVICES := "hood_rp_stats"
const ECONOMY := "hood_rp_economy"
const POLICE := "hood_rp_police"
const JOBS := "jobs"
## Words people may type for an app besides its name.
const APP_WORDS := {"jobs": "work skills courier taxi driver", CONTACTS: "friends phone call people", SERVICES: "help taxi police",
	ECONOMY: "bank money cash", "map": "where", "hood_rp_vehicles": "car garage", "hood_rp_leases": "rent flat house property",
	"hood_rp_texts": "messages sms", "hood_rp_records": "wanted files", "hood_rp_darkweb": "illegal kastel"}

var hood
var net: Node
var _Row: GDScript
var _sources := {}                  # owner -> Callable() -> Array
var _views: Array[Dictionary] = []  # {phone, fx, root, list, query, scroll} per built phone
var _up := {}                       # the one in use, {} when closed
var _from: StringName = &""         # the page under the search
var _rows: Array = []               # what this player can open, made when the search opened
var _shown: Array = []              # what the list shows now
var _query := ""
var _pick := -1
var _recent: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	_read_recent()
	add_source("old_apps", _old_apps)
	# A page the game knows by its Back only: no icon, so the phone keeps its nine.
	var mod_apps: Variant = (PhoneWindow as Script).get(&"mod_apps")
	if mod_apps is Dictionary and not (mod_apps as Dictionary).is_read_only():
		(mod_apps as Dictionary)[APP] = {"id": APP, "label": "Search", "build": _no_page,
			"on_back": _game_back}
	hood.phone.on_built(_on_built)
	net.active_changed.connect(func(_on: bool) -> void: back())


func _exit_tree() -> void:
	back()
	var mod_apps: Variant = (PhoneWindow as Script).get(&"mod_apps")
	if mod_apps is Dictionary and not (mod_apps as Dictionary).is_read_only():
		(mod_apps as Dictionary).erase(APP)
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _no_page(_page, _phone) -> void:
	pass


## The game's Back (right mouse button, the pad's B) while our page is up.
func _game_back(_page, _phone) -> bool:
	back()
	return true


## Another view's pages and actions (the header says what a row is). The same owner replaces its own.
func add_source(owner_name: String, rows: Callable) -> void:
	_sources[owner_name] = rows


# ------------------------------------------------------------------ the key

func _unhandled_input(event: InputEvent) -> void:
	if not net.active or not event.is_pressed():
		return
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object or not is_instance_valid(binds) or not bool((binds as Object).call(&"pressed", event, KEY)):
		return
	var phone: Object = UIManager.find_window(&"phone")
	if phone == null:
		return
	if bool(phone.get(&"is_open")):
		get_viewport().set_input_as_handled()
		if is_up():
			back()
		else:
			open_search(phone)
		return
	if not _may_take_out():
		return
	get_viewport().set_input_as_handled()
	var item: Variant = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
	if item is Object and is_instance_valid(item) and not bool((item as Object).call(&"phone_key")):
		return   # no phone on you: the phone counter opened, as with the phone key
	UIManager.open(&"phone")
	if bool(phone.get(&"is_open")):
		open_search(phone)


## The phone key's own rules: a living body of yours, no chat box, no window in the way.
func _may_take_out() -> bool:
	if UIManager.has_method(&"_phone_key_works") and not bool(UIManager.call(&"_phone_key_works")):
		return false
	return not UIManager.has_blocking_window()


# ------------------------------------------------------------------ what can be opened

func _layout() -> Object:
	var v: Variant = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _view(view_name: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var v: Variant = (views as Dictionary).get(view_name) if views is Dictionary else null
	return v as Object if v is Object and is_instance_valid(v) else null


## Everything this player can open right now: [{id, title, place, words, app, go}].
func destinations(phone) -> Array:
	var layout := _layout()
	if layout == null or not net.active:
		return []
	var out: Array = []
	var seen := {}
	var can := {}
	for app: Dictionary in hood.phone.app_list():
		var id := String(app.get("id", ""))
		if seen.has(id):
			continue
		can[id] = bool(layout.call(&"can_open", phone, id))
		if not bool(can[id]):
			continue
		seen[id] = true
		out.append({"id": id, "title": _app_title(id), "place": "", "words": String(APP_WORDS.get(id, "")), "app": id,
			"go": _open.bind(id)})
	for owner_name: String in _sources:
		var rows: Callable = _sources[owner_name]
		if not rows.is_valid():
			continue
		var given: Variant = rows.call()
		if not given is Array:
			continue
		for row: Variant in given:
			if not row is Dictionary:
				continue
			var r: Dictionary = row
			var id := String(r.get("id", ""))
			var app := String(r.get("app", ""))
			if id == "" or seen.has(id) or (app != "" and not bool(can.get(app, layout.call(&"can_open", phone, app)))):
				continue
			seen[id] = true
			out.append({"id": id, "title": String(r.get("title", id)), "place": _app_title(app) if app != "" else "",
				"words": String(r.get("words", "")), "app": app, "go": r.get("go", Callable())})
	return out


func _app_title(id: String) -> String:
	for app: Dictionary in hood.phone.app_list():
		if String(app.get("id", "")) == id:
			return hood.t(String(app.get("label", id)))
	return id


## The rows a text finds, best first: names that start with it, then words that do, then the rest. Every typed word
## must be in the row's name, its app or its extra words.
static func filter(rows: Array, query: String) -> Array:
	var words := query.to_lower().split(" ", false)
	if words.is_empty():
		return rows.duplicate()
	var first: Array = []
	var second: Array = []
	var third: Array = []
	for row: Dictionary in rows:
		var title := String(row["title"]).to_lower()
		var all := title + " " + String(row.get("place", "")).to_lower() + " " + String(row.get("words", "")).to_lower()
		var hit := true
		for w: String in words:
			if not all.contains(w):
				hit = false
				break
		if not hit:
			continue
		if title.begins_with(words[0]):
			first.append(row)
		elif (" " + title).contains(" " + words[0]):
			second.append(row)
		else:
			third.append(row)
	return first + second + third


## The apps that are not converted to the kit yet: their pages and actions. When you convert one, give it its own source
## and take its rows out here.
func _old_apps() -> Array:
	var out: Array = []
	var police := _view("police")
	if police != null and police.has_method(&"home_plan"):
		for section: Dictionary in police.call(&"home_plan"):
			if not bool(section.get("drill", false)) or not section.get("rows") is Array or (section["rows"] as Array).is_empty():
				continue
			out.append({"id": "police_" + String(section["id"]), "title": String(section["rows"][0].get("title", "")), "app": POLICE,
				"go": _then.bind(POLICE, "police", &"_open_section", String(section["id"]))})
	return out


func _open(phone, app: String) -> void:
	var jobs: Variant = Engine.get_meta(&"hood_rp_jobs") if app == JOBS and Engine.has_meta(&"hood_rp_jobs") else null
	if jobs is Object and is_instance_valid(jobs):
		(jobs as Object).call(&"to_front", phone)
	var layout := _layout()
	if layout != null:
		layout.call(&"open_app", phone, app)


## Open an app, then one of its pages. `phone` comes first: the rest is bound.
func _then(phone, app: String, view_name: String, method: StringName, arg: Variant) -> void:
	if app != "":
		_open(phone, app)
	var v := _view(view_name)
	if v == null or not v.has_method(method):
		return
	if arg == null:
		v.call(method)
	else:
		v.call(method, arg)


# ------------------------------------------------------------------ the page

func _on_built(phone, fx: Control) -> void:
	var parent := fx.get_parent() as Control if fx != null else null
	if parent == null or _views.any(func(v: Dictionary) -> bool: return v["phone"] == phone):
		return
	var root := VBoxContainer.new()
	root.name = "HoodRpSearch"
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 8)
	parent.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # set_anchors_preset alone keeps its width of 0
	root.offset_top = 26    # between phone_frame.gd's strip and bar
	root.offset_bottom = -38
	root.add_child(_Row.header(hood.t("Search")))
	var field := PanelContainer.new()
	field.name = "Field"
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_theme_stylebox_override("panel", _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG, _Row.BORDER))
	var query: Label = _Row.number_label("", 18, PhoneWindow.FG)
	query.name = "Query"
	query.clip_text = true
	field.add_child(query)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(side, _Row.MARGIN)
	pad.add_child(field)
	root.add_child(pad)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	phone._style_scroll(scroll)
	root.add_child(scroll)
	var holder := MarginContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(holder)
	var list := VBoxContainer.new()
	list.name = "List"
	holder.add_child(list)
	_Row.column(list)
	holder.add_theme_constant_override("margin_top", 0)
	_views.append({"phone": phone, "fx": fx, "root": root, "list": list, "query": query, "scroll": scroll})


func is_up() -> bool:
	return not _up.is_empty()


## What the list shows now, in order (tester): the ids.
func shown_ids() -> Array:
	return _shown.map(func(r: Dictionary) -> String: return String(r["id"]))


## Set the text (tester, and the key handler).
func set_query(text: String) -> void:
	_query = text.left(QUERY_MAX)
	_pick = 0 if _query != "" else -1
	_draw()


func open_search(phone) -> void:
	if is_up() or not net.active:
		return
	if phone.has_method(&"is_ringing") and bool(phone.is_ringing()):
		return
	if StringName(phone.get(&"_page")) == &"incoming":
		return
	for v: Dictionary in _views:
		if v["phone"] == phone:
			_up = v
	if _up.is_empty():
		return
	_from = StringName(phone.get(&"_page"))
	_rows = destinations(phone)
	var mod_apps: Variant = (PhoneWindow as Script).get(&"mod_apps")
	if mod_apps is Dictionary and (mod_apps as Dictionary).has(APP):
		phone.set(&"_page", PAGE)
	else:
		_from = &""   # no page of our own in this game version: Back leaves from the page under the search
	(_up["fx"] as Control).visible = false
	(_up["root"] as Control).visible = true
	set_query("")
	var keys: Variant = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	if keys is Object and is_instance_valid(keys):
		(keys as Object).call(&"begin", self, _on_key, _up["root"])


## Back to the screen the player came from.
func back() -> void:
	if not is_up():
		return
	var v := _up
	_up = {}
	var keys: Variant = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	if keys is Object and is_instance_valid(keys):
		(keys as Object).call(&"end", self)
	_rows = []
	_shown = []
	if is_instance_valid(v["root"]):
		(v["root"] as Control).visible = false
	if is_instance_valid(v["fx"]):
		(v["fx"] as Control).visible = true
	if is_instance_valid(v["phone"]) and StringName(v["phone"].get(&"_page")) == PAGE:
		v["phone"].set(&"_page", _from)


func _process(_delta: float) -> void:
	if not is_up():
		return
	var phone: Variant = _up["phone"]
	if not is_instance_valid(phone) or not bool(phone.get(&"is_open")):
		back()
	elif _from != &"" and StringName(phone.get(&"_page")) != PAGE:
		back()   # the phone went to another page by itself: a call, a closed app


func _on_key(event: InputEventKey) -> void:
	match event.keycode:
		KEY_ESCAPE:
			back()
		KEY_ENTER, KEY_KP_ENTER:
			if not _shown.is_empty():
				_go(_shown[maxi(_pick, 0)])
		KEY_DOWN, KEY_UP:
			if not _shown.is_empty():
				_pick = clampi(_pick + (1 if event.keycode == KEY_DOWN else -1), 0, _shown.size() - 1)
				_draw()
		_:
			var keys: Variant = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
			if keys is Object and is_instance_valid(keys):
				var text := String((keys as Object).call(&"edit", _query, event, QUERY_MAX))
				if text != _query:
					set_query(text)


func _go(row: Dictionary) -> void:
	if not is_up():
		return
	var phone = _up["phone"]
	var id := String(row["id"])
	_recent.erase(id)
	_recent.push_front(id)
	_recent = _recent.slice(0, RECENT_MAX)
	_write_recent()
	back()
	var layout := _layout()
	if layout != null:
		layout.call(&"clear_came_from")
	var go: Callable = row["go"]
	if go.is_valid():
		go.call(phone)


func _draw() -> void:
	if not is_up():
		return
	(_up["query"] as Label).text = _query + "_" if _query != "" else hood.t("Type to search") + "_"
	(_up["query"] as Label).add_theme_color_override("font_color", PhoneWindow.FG if _query != "" else PhoneWindow.DIM)
	var list: VBoxContainer = _up["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	_shown = []
	var picked: Control = null
	if _query == "":
		var recent: Array = []
		for id: String in _recent:
			for row: Dictionary in _rows:
				if String(row["id"]) == id:
					recent.append(row)
		if not recent.is_empty():
			list.add_child(_Row.head(hood.t("Recent")))
			picked = _add_rows(list, recent)
			list.add_child(_Row.head(hood.t("Everything")))
		var rest := _rows.filter(func(r: Dictionary) -> bool: return not recent.has(r))
		var other := _add_rows(list, rest)
		picked = other if other != null else picked
	else:
		picked = _add_rows(list, filter(_rows, _query))
		if _shown.is_empty():
			list.add_child(_Row.para(hood.t("Nothing called \"%s\". Try a shorter word.") % _query))
	if picked != null and _pick > 0:
		_keep_in_view.call_deferred(_up["scroll"], picked)
	else:
		(_up["scroll"] as ScrollContainer).scroll_vertical = 0


## Add rows to the list; the picked one among them, or null.
func _add_rows(list: VBoxContainer, rows: Array) -> Control:
	var picked: Control = null
	for row: Dictionary in rows:
		var at := _shown.size()
		_shown.append(row)
		var btn: Button = _Row.row(String(row["title"]), String(row["place"]), PhoneWindow.DIM, _go.bind(row))
		if at == _pick:
			_Row.select(btn, true)
			picked = btn
		list.add_child(btn)
	return picked


func _keep_in_view(scroll: Variant, row: Variant) -> void:
	if is_instance_valid(scroll) and is_instance_valid(row) and (row as Control).is_inside_tree():
		(scroll as ScrollContainer).ensure_control_visible(row as Control)


# ------------------------------------------------------------------ recents, kept on this computer

func _read_recent() -> void:
	if not FileAccess.file_exists(FILE):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if data is Array:
		for id: Variant in data:
			if id is String and _recent.size() < RECENT_MAX:
				_recent.append(id)


func _write_recent() -> void:
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_recent))
