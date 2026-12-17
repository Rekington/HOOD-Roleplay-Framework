extends Node
## Blueprints window (J91; server hood_rp_server/modules/blueprints.gd, docs/blueprints.md). By Rekington. All rights reserved (private test build, see LICENSE).
## Two uses of one window, both a drilldown (category, recipe, its page):
## - SHOP, opened by the Lucky 14 cashier's BLUEPRINTS: every blueprint, what it makes and needs, and BUY.
## - BENCH, from the BLUEPRINTS slice on the Quick menu ring (hold Z) beside any crafting or electronics bench: the
##   blueprints you own, the materials you carry of those needed, and CRAFT. A craft runs a few seconds beside the
##   bench and can be stopped; nothing is taken before it is done.
## Never on a police phone. Shows and asks only: the server decides, prices and materials included.
##
## Messages: blueprints {op: open | buy | craft | cancel, mode, recipe}; blueprints_state {ok, reason, mode, open,
## recipes [{id, name, group, price, owned, engineering, lockwork, seconds, materials [{name, count, have}], why}],
## job {id, left, total} or {}}; blueprints_result {ok, op, text}. While open it asks again every POLL seconds.
## The bench's own recipes ask for more parts here (J99, 2026-12-16): the server's list (shared BENCH_SHARED) is put
## on this game's recipes, so its bench shows and counts them, and taken off again when you leave.
## J35, while the server's `underground_trust` is on: a row per gun with a serial in the pockets (group SERIALS) is work
## too, its first button reads the row's `act`.
## J67, while the server's `crafting_pipeline` is on: a recipe may carry steps [{name, seconds}] and step (the next one,
## from 0), the job its step. The page lists them and CRAFT starts one step at a time. craft_noise {at: [x, y, z]}:
## somebody works at that bench, played there with the game's bench sound. The parts' items are registered here always.
## needs_blueprint(item id) is for patches/blueprints_bench_list.gd: the bench's own list leaves those items out.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast,
## UIManager.find_window, GameState.format_money; views/interact.gd add_slice.

const META := &"hood_rp_blueprints"
const WINDOW := &"hood_rp_blueprints"
const FEATURE := "blueprints"
const SLICE := "blueprints"
const SHARED := "blueprint_items"
const BENCH_SHARED := "blueprint_bench_extra"
const OWN_EXTRA := &"hood_rp_own_extra"   # meta on a RecipeData: its own extra_inputs (same on the server)
const BENCH_GROUP := &"crafting_station"
const STATIONS := ["crafting_table", "electronics_bench"]
const NEAR := 3.0           # metres from a bench: the slice and the hint (the server's own limit is a little wider)
const HINT_EVERY := 900.0   # seconds between two hints
const LOOK_EVERY := 1.0
const POLL := 2.0
const ASK_WAIT_MS := 4000
const WORK_SOUND := &"crafting_table_craft"   # props/crafting_table.gd SMELT_SOUND
const SHOP := "shop"
const BENCH := "bench"

## Keep equal to hood_rp_server modules/crafting.gd CRAFT_ITEMS.
const CRAFT_ITEMS := {
	"hood_rp_gpu": {"base": "circuit_board", "fields": {"display_name": "GPU",
		"description": "A graphics card built at a bench. Miners run on these.", "max_stack": 8, "sell_value": 54,
		"buy_price": 0}},
	"hood_rp_pistol_parts": {"base": "gear", "fields": {"display_name": "Pistol Parts",
		"description": "Barrel, slide and springs. Only fit a pistol.", "max_stack": 4, "sell_value": 90,
		"buy_price": 0, "illegal": true, "is_scrappable": false}},
	"hood_rp_shotgun_parts": {"base": "gear", "fields": {"display_name": "Shotgun Parts",
		"description": "Barrel, pump and springs. Only fit a shotgun.", "max_stack": 4, "sell_value": 140,
		"buy_price": 0, "illegal": true, "is_scrappable": false}},
	"hood_rp_rifle_parts": {"base": "gear", "fields": {"display_name": "Rifle Parts",
		"description": "Barrel, bolt and springs. Only fit a rifle.", "max_stack": 4, "sell_value": 180,
		"buy_price": 0, "illegal": true, "is_scrappable": false}},
}

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _group := ""             # the category page shown, "" = the categories
var _recipe := ""            # the recipe page shown
var _left := 0.0             # seconds left on the running craft, counted down here between two answers
var _asked_at := -100000     # ticks msec of the ask that may open the window
var _preview := false        # tester: made-up state, nothing is sent
var _sent: Array = []        # tester: what the buttons would have sent during a preview
var _near := false
var _look_in := 0.0
var _poll_in := 0.0
var _hint_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	register_craft_items(hood)
	hood.ui.window(WINDOW, "Blueprints", _build, {"width": 460, "on_open": _on_open, "on_close": _on_close})
	net.on("blueprints_state", _on_state)
	net.on("blueprints_result", _on_result)
	net.on("craft_noise", _on_noise)
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


static func register_craft_items(api) -> void:
	for id: String in CRAFT_ITEMS:
		var row: Dictionary = CRAFT_ITEMS[id]
		var base := StringName(String(row["base"]))
		if not ItemDB.has_item(StringName(id)) and ItemDB.has_item(base):
			api.items.derive(base, StringName(id), row["fields"], "hood_rp")


func _on_noise(data: Variant) -> void:
	var at: Variant = (data as Dictionary).get("at") if data is Dictionary else null
	if at is Array and (at as Array).size() == 3:
		work_sound(Vector3(float(at[0]), float(at[1]), float(at[2])))


## Plays the game's bench sound at the bench standing here. Null when this game has no bench there or no such sound.
func work_sound(at: Vector3) -> Node:
	for node: Node in get_tree().get_nodes_in_group(BENCH_GROUP):
		if node is Node3D and node.is_inside_tree() and not node.has_meta(&"build_ghost") \
				and (node as Node3D).global_position.distance_to(at) <= 1.0:
			return Sfx.play_at(WORK_SOUND, node as Node3D, -8.0)
	return null


func _on_active(on: bool) -> void:
	_match_bench()
	if not on:
		_near = false
		_shut()


func _add_slice() -> void:
	var menu := _menu()
	if menu != null and menu.has_method(&"add_slice"):
		menu.call(&"add_slice", SLICE, {"label": "BLUEPRINTS", "key": "", "order": 16, "feature": FEATURE,
			"illegal": true, "police": "never", "show": is_near, "run": ask_open})


func _process(delta: float) -> void:
	_hint_in = maxf(_hint_in - delta, 0.0)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look()
	if not _is_open():
		return
	if not _part("job").is_empty():
		_left = maxf(_left - delta, 0.0)
		_show_left()
	if _preview:
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL
		net.request("blueprints", {"op": "open", "mode": _mode()})


## Is the player beside a bench now? The slice shows only then.
func is_near() -> bool:
	return _near


## patches/blueprints_bench_list.gd: is this item made from a blueprint only on this server?
func needs_blueprint(item_id: String) -> bool:
	if net == null or not net.active or not net.feature_on(FEATURE):
		return false
	var items: Variant = net.shared(SHARED, [])
	return items is Array and (items as Array).has(item_id)


## The server's extra parts on the bench's own recipes, from each recipe's own list, so it can't add up. Same as
## hood_rp_server modules/blueprints.gd set_bench_extra.
func _match_bench() -> void:
	var extra := {}
	if net != null and net.active and net.feature_on(FEATURE):
		var told: Variant = net.shared(BENCH_SHARED, {})
		if told is Dictionary:
			extra = told
	for value: Variant in ItemDB.recipes.values():
		var recipe := value as RecipeData
		if recipe == null or not (extra.has(String(recipe.id)) or recipe.has_meta(OWN_EXTRA)):
			continue
		if not recipe.has_meta(OWN_EXTRA):
			recipe.set_meta(OWN_EXTRA, recipe.extra_inputs.duplicate(true))
		var parts: Dictionary = (recipe.get_meta(OWN_EXTRA) as Dictionary).duplicate(true)
		var more: Variant = extra.get(String(recipe.id), {})
		if more is Dictionary:
			for id: Variant in more:
				var mat := StringName(String(id))
				parts[mat] = int(parts.get(mat, 0)) + int((more as Dictionary)[id])
		if recipe.extra_inputs != parts:
			recipe.extra_inputs = parts


func _look() -> void:
	_match_bench()
	var was := _near
	_near = false
	if net == null or not net.active or not net.feature_on(FEATURE) or _police():
		return
	var me: Variant = hood.player()
	if not me is Node3D or not is_instance_valid(me) or not (me as Node3D).is_inside_tree():
		return
	_near = _bench_near((me as Node3D).global_position)
	if _near and not was and _hint_in <= 0.0:
		_hint_in = HINT_EVERY
		hood.ui.toast(hood.t("Blueprints: hold %s") % _quick_key(), 0)


func _bench_near(at: Vector3) -> bool:
	for node: Node in get_tree().get_nodes_in_group(BENCH_GROUP):
		if not node is Node3D or not node.is_inside_tree() or node.has_meta(&"build_ghost"):
			continue
		if not STATIONS.has(str(node.get(&"station_id"))):
			continue
		if (node as Node3D).global_position.distance_to(at) <= NEAR:
			return true
	return false


## The Quick menu key as it is bound now.
func _quick_key() -> String:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds is Object and is_instance_valid(binds) and (binds as Object).has_method(&"guide_key"):
		return String((binds as Object).call(&"guide_key", {"bind": "quick", "key": "Z"}))
	return "Z"


func _menu() -> Object:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	return menu as Object if menu is Object and is_instance_valid(menu) else null


func _police() -> bool:
	var menu := _menu()
	return menu != null and menu.has_method(&"police_phone") and bool(menu.call(&"police_phone"))


# ------------------------------------------------------------------ the server

## Asks the server for the bench; the window opens on its answer.
func ask_open() -> void:
	if not net.request("blueprints", {"op": "open", "mode": BENCH}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return
	_asked_at = Time.get_ticks_msec()


func _on_state(data: Variant) -> void:
	if data is Dictionary and not _preview:
		_take(data)


func _take(d: Dictionary) -> void:
	var asked := Time.get_ticks_msec() - _asked_at < ASK_WAIT_MS
	var open := _is_open()
	if not bool(d.get("ok", false)):
		if asked or (open and String(d.get("mode", "")) == _mode()):
			hood.ui.toast(hood.t(String(d.get("reason", "Not now."))), 2)
			_shut()
		_asked_at = -100000
		return
	if open and String(d.get("mode", "")) != _mode() and not bool(d.get("open", false)):
		return   # the end of a craft while the cashier's window is open
	if not open and not asked and not bool(d.get("open", false)):
		return
	_asked_at = -100000
	var changed := _shape(d) != _shape(_data)
	_data = d.duplicate(true)
	_left = float(_part("job").get("left", 0.0))
	if not open:
		hood.ui.open(WINDOW)
	elif changed:
		_refresh()


## A state without what only counts down, so the window is not rebuilt under the mouse for it.
func _shape(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	out.erase("open")
	if out.get("job") is Dictionary:
		(out["job"] as Dictionary).erase("left")
	return out


func _on_result(data: Variant) -> void:
	if data is Dictionary and String(data.get("text", "")) != "":
		hood.ui.toast(hood.t(String(data["text"])), 1 if bool(data.get("ok", false)) else 2)


## Tester: shows a made-up state without asking the server; {} closes it again.
func preview(state: Dictionary) -> void:
	_sent = []
	if state.is_empty():
		_shut()
		_preview = false
		return
	_preview = true
	_data = state.duplicate(true)
	_left = float(_part("job").get("left", 0.0))
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


## Tester: the requests the buttons would have sent since the last preview() call.
func preview_sent() -> Array:
	return _sent


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_poll_in = POLL
	_group = ""
	_recipe = ""
	_refresh()


func _on_close(_w: Node) -> void:
	_data = {}
	_group = ""
	_recipe = ""


func _is_open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _shut() -> void:
	if _is_open():
		hood.ui.close(WINDOW)


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_draw_job()
	var row := _row(_recipe)
	if not row.is_empty():
		_draw_recipe(row)
	elif _group != "" and not _in_group(_group).is_empty():
		_recipe = ""
		_draw_group()
	else:
		_group = ""
		_recipe = ""
		_draw_groups()
	_box.add_child(_named("Close", hood.ui.button("CLOSE", _shut)))


## The craft that runs now, on every page: how long it still takes, and STOP.
func _draw_job() -> void:
	var job := _part("job")
	if job.is_empty():
		return
	_box.add_child(_named("Job", _line("")))
	_box.add_child(_named("Stop", hood.ui.button("STOP", _send.bind("cancel", ""))))
	_box.add_child(hood.ui.rule())
	_show_left()


func _show_left() -> void:
	var label: Node = _box.get_node_or_null(^"Job") if is_instance_valid(_box) else null
	if label is Label:
		var row := _row(String(_part("job").get("id", "")))
		var steps := _steps_of(row)
		var at := int(_part("job").get("step", 0))
		if at >= 0 and at < steps.size():
			(label as Label).text = hood.t("%s, step %d of %d: %d s") % [hood.t(String(steps[at].get("name", ""))), at + 1,
				steps.size(), ceili(_left)]
		else:
			(label as Label).text = hood.t("Making %s: %d s") % [String(row.get("name", "it")), ceili(_left)]


func _draw_groups() -> void:
	var groups := PackedStringArray()
	for row: Dictionary in _rows():
		if not groups.has(String(row.get("group", ""))):
			groups.append(String(row.get("group", "")))
	if groups.is_empty():
		_box.add_child(_named("Empty", hood.ui.title(hood.t("No blueprints yet"))))
		_box.add_child(_named("Where", _line(hood.t("Ask the Lucky 14 cashier."))))
		return
	for group: String in groups:
		_box.add_child(_named("Group_" + group, hood.ui.button("%s  %d" % [group, _in_group(group).size()],
			_go.bind(group, ""))))


func _draw_group() -> void:
	_box.add_child(_named("Title", hood.ui.title(_group)))
	for row: Dictionary in _in_group(_group):
		var label := String(row.get("name", "?"))
		if _mode() == SHOP:
			label += "  " + ("OWNED" if bool(row.get("owned", false)) else GameState.format_money(int(row.get("price", 0))))
		_box.add_child(_named("Recipe_" + String(row["id"]), hood.ui.button(label, _go.bind(_group, String(row["id"])))))
	_box.add_child(_named("Back", hood.ui.button("BACK", _go.bind("", ""))))


func _draw_recipe(row: Dictionary) -> void:
	_box.add_child(_named("Title", hood.ui.title(String(row.get("name", "?")))))
	var lines := PackedStringArray()
	for mat: Variant in row.get("materials", []):
		if mat is Dictionary:
			lines.append(hood.t("%d %s, you have %d") % [int(mat.get("count", 0)), String(mat.get("name", "?")),
				int(mat.get("have", 0))])
	_box.add_child(_named("Materials", _line("\n".join(lines))))
	_box.add_child(_named("Skills", _line(hood.t("%s, %d s at a bench") % [_skills(row), int(row.get("seconds", 0))])))
	var steps := _steps_of(row)
	var at := int(row.get("step", 0))
	if not steps.is_empty():
		_box.add_child(_named("Steps", _line(_steps_text(steps, at))))
	var why := String(row.get("why", ""))
	if why == "" and _mode() == BENCH and not _part("job").is_empty():
		why = "Finish this one first."
	var act: Button = hood.ui.button(hood.t(String(row.get("act", "CRAFT"))) if at <= 0 else hood.t("STEP %d") % (at + 1), _send.bind("craft", String(row["id"])))
	if _mode() == SHOP:
		act = hood.ui.button("OWNED" if bool(row.get("owned", false)) else hood.t("BUY %s") \
			% GameState.format_money(int(row.get("price", 0))), _send.bind("buy", String(row["id"])))
	if why != "":
		act.disabled = true
		act.modulate.a = 0.45
	_box.add_child(_named("Act", act))
	if why != "":
		_box.add_child(_named("Why", _line(hood.t(why))))
	_box.add_child(_named("Back", hood.ui.button("BACK", _go.bind(String(row.get("group", "")), ""))))


static func _steps_of(row: Dictionary) -> Array:
	var out: Array = []
	var steps: Variant = row.get("steps", [])
	if steps is Array:
		for step: Variant in (steps as Array):
			if step is Dictionary:
				out.append(step)
	return out


## One line a step: "1. Cut the case, 20 s", "1. Cut the case, done".
func _steps_text(steps: Array, at: int) -> String:
	var lines := PackedStringArray()
	for i: int in range(steps.size()):
		var what: String = hood.t(String(steps[i].get("name", "")))
		if i < at:
			lines.append(hood.t("%d. %s, done") % [i + 1, what])
		else:
			lines.append(hood.t("%d. %s, %d s") % [i + 1, what, int(steps[i].get("seconds", 0))])
	return "\n".join(lines)


func _skills(row: Dictionary) -> String:
	var out := PackedStringArray()
	if int(row.get("engineering", 0)) > 0:
		out.append(hood.t("Engineering %d") % int(row["engineering"]))
	if int(row.get("lockwork", 0)) > 0:
		out.append(hood.t("Lockwork %d") % int(row["lockwork"]))
	return ", ".join(out) if not out.is_empty() else hood.t("No skill needed")


func _go(group: String, recipe: String) -> void:
	_group = group
	_recipe = recipe
	_refresh()


func _send(op: String, recipe: String) -> void:
	var ask := {"op": op, "mode": _mode(), "recipe": recipe}
	if _preview:
		_sent.append(ask)
		return
	_poll_in = POLL
	if not net.request("blueprints", ask):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


# ------------------------------------------------------------------ helpers

func _mode() -> String:
	return String(_data.get("mode", BENCH))


func _rows() -> Array:
	var out: Array = []
	var rows: Variant = _data.get("recipes", [])
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary and String((row as Dictionary).get("id", "")) != "":
				out.append(row)
	return out


func _in_group(group: String) -> Array:
	return _rows().filter(func(row: Dictionary) -> bool: return String(row.get("group", "")) == group)


func _row(id: String) -> Dictionary:
	for row: Dictionary in _rows():
		if id != "" and String(row["id"]) == id:
			return row
	return {}


func _part(key: String) -> Dictionary:
	var v: Variant = _data.get(key)
	return v if v is Dictionary else {}


func _line(text: String) -> Label:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c
