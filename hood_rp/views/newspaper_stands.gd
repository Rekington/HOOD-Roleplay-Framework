extends Node
## The stack of The Brookhatten Herald at the counters of the gas stations and grocery shops (J57).
## MIT License, Copyright (c) 2026 Rekington. Server: hood_rp_server modules/newspaper_stands.gd. Docs: docs/newspaper.md
## "The stack". Shows and asks only.
##
## - The server shares where the stacks are, how many papers lie on each and the price (`herald_stands`), so somebody who
##   joins late sees the same stacks. Each is drawn here: folded papers made in code, the upper half of the print of our
##   own sheet (views/newspaper.gd) on top. Nothing of it is solid, so nobody and nothing at the counter is stopped.
## - Looking at a stack shows the game's own prompt with the price; the interact key asks the server (`herald_take`), and
##   the paper comes into the hands as the game's own unpaid goods do. The Interactable is this client's only (as in
##   parts/power_lines.gd): the game's own interact RPC finds no node on the server and stops.
## - The price is put on the item, so the game's "Buy Items [$]" says what the server takes.
## - Does nothing on a server that isn't ours: no shared value, no stack, no price.
## - A shop a player runs (row 9): its stack shows only the papers its people put out, at the owner's price (`price` of
##   the shop's row). Whoever may stock it hears `herald_stock` {shops: {id: papers in the back}}; at such a stack the
##   prompt says so and the interact key puts a bundle out: the server sends the bar (`herald_step` {on, seconds, done,
##   label, stop}), walking away stops it.
##
## Game pieces used: WorldRuntime.current; Interactable (verb, display_name, max_distance, prompt_provider, enabled,
## marker_hollow; the host's activate_local); ItemDB; CarryController.holds_hands_only.

const META := &"hood_rp_newspaper_stands"
const PAPER_META := &"hood_rp_newspaper"     # views/newspaper.gd
const FEATURE := "newspaper"
const SHARE := "herald_stands"
const ITEM_ID := &"hood_rp_newspaper"
const FOLDED := Vector3(0.3, 0.011, 0.2)     # one folded paper, metres
const MOST := 40                             # papers drawn at most
const SEEN := 26.0                           # metres
const REACH := 2.8                           # as the game's shelves
const EVERY := 2.0

## The host of one stack's prompt: the game's Interactable calls activate_local on its parent.
class Stack extends Node3D:
	var shop := ""
	var view: Object

	func activate_local(_player: Node) -> void:
		if view != null and is_instance_valid(view):
			view.call(&"ask", shop)

var hood
var net: Node
var _rows := {}           # shop id -> {at: Vector3, yaw, left, price}
var _mine := {}           # shop id -> papers in the back we could put out (row 9)
var _step := {}           # the bar of putting papers out: {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null
var _price := 0
var _stacks := {}         # shop id -> Stack
var _mesh: ArrayMesh
var _wait := EVERY


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE:
			_take(value))
	net.active_changed.connect(func(on: bool) -> void:
		_mine = {}
		_step = {}
		_show_step()
		_take(net.shared(SHARE, {}) if on else {}))
	net.on("herald_stock", _on_stock)
	net.on("herald_step", _on_step)
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	_take({})


## The world comes and goes with the map: put back what is missing.
func _process(delta: float) -> void:
	if not _step.is_empty():
		_draw_step()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	if not _rows.is_empty() or not _stacks.is_empty():
		_sync()


func ask(shop: String) -> void:
	if net != null and net.active:
		net.request("herald_take", {"shop": shop})


func _take(value: Variant) -> void:
	_rows = {}
	_price = 0
	if value is Dictionary and net != null and net.active:
		_price = maxi(0, int((value as Dictionary).get("price", 0)))
		var shops: Variant = (value as Dictionary).get("shops")
		for id: Variant in shops if shops is Dictionary else {}:
			var row: Variant = shops[id]
			var at: Variant = (row as Dictionary).get("at") if row is Dictionary else null
			if at is Array and (at as Array).size() == 3:
				_rows[String(id)] = {"at": Vector3(float(at[0]), float(at[1]), float(at[2])), "yaw": float(row.get("yaw", 0.0)),
					"left": clampi(int(row.get("left", 0)), 0, MOST), "price": maxi(0, int(row.get("price", 0)))}
	var item := ItemDB.get_item(ITEM_ID)
	if item != null:
		item.buy_price = _price
	_sync()


func _sync() -> void:
	var world: Node = null
	if WorldRuntime.current != null and is_instance_valid(WorldRuntime.current) and WorldRuntime.current.is_inside_tree():
		world = WorldRuntime.current
	for id: String in _stacks.keys():
		var old: Variant = _stacks[id]
		if world != null and _rows.has(id) and is_instance_valid(old) and (old as Node).is_inside_tree():
			continue
		_stacks.erase(id)
		if is_instance_valid(old):
			(old as Node).queue_free()
	if world == null:
		return
	for id: String in _rows:
		if not _stacks.has(id):
			var made := _make(id)
			world.add_child(made)
			_stacks[id] = made
		var stack: Stack = _stacks[id]
		var row: Dictionary = _rows[id]
		stack.global_position = row["at"]
		stack.global_rotation = Vector3(0.0, float(row["yaw"]), 0.0)
		(stack.get_node(^"Papers") as MultiMeshInstance3D).multimesh.visible_instance_count = int(row["left"])
		(stack.get_node(^"Interactable") as Interactable).enabled = int(row["left"]) > 0 or int(_mine.get(id, 0)) > 0


func _make(id: String) -> Stack:
	var stack := Stack.new()
	stack.name = "RPHeraldStack_" + id.validate_node_name()
	stack.shop = id
	stack.view = self
	var papers := MultiMeshInstance3D.new()
	papers.name = "Papers"
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	if _mesh == null:
		_mesh = folded_mesh()
	many.mesh = _mesh
	many.instance_count = MOST
	many.visible_instance_count = 0
	for i in MOST:   # nobody piles them up perfectly straight
		var turn := deg_to_rad(3.0 * sin(i * 2.4))
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn),
			Vector3(0.004 * sin(i * 1.7), i * FOLDED.y, 0.004 * cos(i * 3.1))))
	papers.multimesh = many
	var paper: Variant = Engine.get_meta(PAPER_META) if Engine.has_meta(PAPER_META) else null
	if paper is Object:
		papers.material_override = (paper as Object).get(&"_plain") as Material
	papers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	papers.visibility_range_end = SEEN
	stack.add_child(papers)
	var target := Interactable.new()
	target.name = "Interactable"
	target.display_name = "The Brookhatten Herald"
	target.verb = "Take"
	target.max_distance = REACH
	target.marker_hollow = true          # as every unpaid thing: hands only
	target.sound_on_interact = &""       # the hands make the sound
	target.punch_on_interact = false
	target.prompt_provider = _prompt.bind(id)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(FOLDED.x + 0.04, 0.18, FOLDED.z + 0.04)
	shape.shape = box
	shape.position = Vector3(0.0, 0.09, 0.0)
	target.add_child(shape)
	stack.add_child(target)
	return stack


func _prompt(player: Node, id := "") -> String:
	if int(_mine.get(id, 0)) > 0:
		return "Put papers out  ·  %d in the back" % int(_mine[id])
	var text := "Take The Brookhatten Herald  ·  $%d" % price_of(id)
	var hands: Variant = player.get(&"carry") if player != null else null
	if hands is Object and bool((hands as Object).call(&"holds_hands_only")):
		text += "  ·  hands full"
	return text


## One folded paper lying down, its foot at 0, the top of the print away from +Z: the upper half of the sheet's print
## above, plain paper (the print's own margin) around and below.
static func folded_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := FOLDED.x * 0.5
	var y := FOLDED.y
	var z := FOLDED.z * 0.5
	var edge := 0.0015      # the top is a little smaller than the foot, so the papers of a stack stand apart
	var tx := x - edge
	var tz := z - edge
	var top := [Vector3(-tx, y, -tz), Vector3(tx, y, -tz), Vector3(tx, y, tz), Vector3(-tx, y, tz)]
	var foot := [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]
	_quad(st, top, Vector3.UP, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5)])
	var blank := Vector2(0.012, 0.012)
	var plain := [blank, blank, blank, blank]
	_quad(st, [top[3], top[2], foot[2], foot[3]], Vector3.BACK, plain)
	_quad(st, [top[1], top[0], foot[0], foot[1]], Vector3.FORWARD, plain)
	_quad(st, [top[2], top[1], foot[1], foot[2]], Vector3.RIGHT, plain)
	_quad(st, [top[0], top[3], foot[3], foot[0]], Vector3.LEFT, plain)
	return st.commit()


## Four corners, clockwise seen from outside.
static func _quad(st: SurfaceTool, at: Array, normal: Vector3, uv: Array) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uv[i])
		st.add_vertex(at[i])


## What a copy costs at this stack: the owner's price in a player's shop, else the Herald's.
func price_of(id: String) -> int:
	var own := int((_rows.get(id, {}) as Dictionary).get("price", 0))
	return own if own > 0 else _price


# ------------------------------------------------------------------ a player's shop (row 9)

func _on_stock(d: Variant) -> void:
	_mine = {}
	var shops: Variant = (d as Dictionary).get("shops") if d is Dictionary else null
	for id: Variant in shops if shops is Dictionary else {}:
		if (shops[id] is int or shops[id] is float) and int(shops[id]) > 0:
			_mine[str(id)] = int(shops[id])
	_sync()


func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": str(data.get("label", "")), "stop": str(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show_step()


## The bar, as the cleaner's (views/cleaner.gd): a line of text and a bar low in the middle of the screen.
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpHeraldStockHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -240.0
	box.offset_bottom = -200.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_label = hood.ui.text("", false)
	_label.name = "Label"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_back = ColorRect.new()
	_back.name = "Bar"
	_back.color = UITheme.PANEL_LIGHT
	_back.custom_minimum_size = Vector2(320, 8)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_back)
	_fill = ColorRect.new()
	_fill.name = "Fill"
	_fill.color = UITheme.ACCENT
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size = Vector2(0, 8)
	_back.add_child(_fill)
	_hud = root
	_show_step()
	return root


func _show_step() -> void:
	if not is_instance_valid(_hud):
		return
	_hud.visible = not _step.is_empty()
	_draw_step()


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud) or not is_instance_valid(_label):
		return
	var done := clampf(float(_step["from"]) + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0),
		0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


# ------------------------------------------------------------------ for the tester (parts/selftest_newspaper.gd)

## {listed, price, problem, at, left}: what is wrong with this shop's stack here, "" when it stands as shared.
func report(id: String) -> Dictionary:
	var out := {"listed": _rows.has(id), "price": price_of(id), "problem": ""}
	if not _rows.has(id):
		return out
	_sync()
	var row: Dictionary = _rows[id]
	out["at"] = str(row["at"])
	out["left"] = row["left"]
	var stack: Variant = _stacks.get(id)
	var item := ItemDB.get_item(ITEM_ID)
	if not is_instance_valid(stack) or not (stack as Node).is_inside_tree():
		out["problem"] = "no stack in the world"
		return out
	var papers := (stack as Node).get_node(^"Papers") as MultiMeshInstance3D
	var target := (stack as Node).get_node(^"Interactable") as Interactable
	if not papers.is_visible_in_tree() or papers.multimesh.visible_instance_count != int(row["left"]):
		out["problem"] = "the papers are not drawn"
	elif papers.material_override == null or papers.multimesh.mesh.get_aabb().size.x < 0.2:
		out["problem"] = "the papers have no print or no size"
	elif (stack as Node3D).global_position.distance_to(row["at"]) > 0.01:
		out["problem"] = "the stack is somewhere else"
	elif target.enabled != (int(row["left"]) > 0 or int(_mine.get(id, 0)) > 0) \
			or (int(_mine.get(id, 0)) <= 0 and not _prompt(null, id).contains("$%d" % price_of(id))):
		out["problem"] = "the prompt reads '%s'" % _prompt(null, id)
	elif _price < 1 or item == null or int(item.buy_price) != _price:
		out["problem"] = "the item costs $%d, the stack $%d" % [int(item.buy_price) if item != null else -1, _price]
	elif not (stack as Node).find_children("*", "PhysicsBody3D", true, false).is_empty():
		out["problem"] = "the stack is solid"
	return out


## herald_stock_view: a made up stack of a player's shop with its own price, the prompt for whoever stocks it, and the bar
## on the screen with a size. Everything is as it was afterwards. "" when all is right.
func stock_report() -> String:
	var rows_was := _rows.duplicate(true)
	var mine_was := _mine.duplicate()
	var step_was := _step.duplicate()
	var bad := ""
	_rows["rp_test_shop"] = {"at": Vector3(0, -500, 0), "yaw": 0.0, "left": 0, "price": 3}
	if price_of("rp_test_shop") != 3 or not _prompt(null, "rp_test_shop").contains("$3"):
		bad = "the owner's price is not on the prompt: %s" % _prompt(null, "rp_test_shop")
	_on_stock({"shops": {"rp_test_shop": 10}})
	if bad == "" and not _prompt(null, "rp_test_shop").contains("10 in the back"):
		bad = "whoever stocks the shop is not asked to put papers out: %s" % _prompt(null, "rp_test_shop")
	_on_stock({"shops": {"rp_test_shop": "ten"}})
	if bad == "" and not _mine.is_empty():
		bad = "a wrong herald_stock was taken"
	_on_step({"on": true, "seconds": 6.0, "done": 0.5, "label": "Putting papers out", "stop": "walk away to stop"})
	if bad == "" and is_instance_valid(_hud) and is_instance_valid(_back):
		_draw_step()
		var rect := _back.get_global_rect()
		var screen := _hud.get_viewport_rect().size
		if not _hud.is_visible_in_tree() or rect.size.x < 100.0 or rect.size.y < 4.0 or rect.position.x < 0.0 \
				or rect.position.y < 0.0 or rect.end.x > screen.x or rect.end.y > screen.y:
			bad = "the bar is not on the screen: %s" % rect
		elif _fill.size.x <= 0.0:
			bad = "the bar is not filling"
		elif not _label.text.contains("PUTTING PAPERS OUT"):
			bad = "the bar's text reads '%s'" % _label.text
	elif bad == "":
		bad = "no bar"
	_on_step({"on": false})
	if bad == "" and is_instance_valid(_hud) and _hud.visible:
		bad = "the bar did not go"
	_rows = rows_was
	_mine = mine_was
	_step = step_was
	_show_step()
	_sync()
	return bad
