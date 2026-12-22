extends Node
## The talk window's reply list, for every NPC: Leave and Back stand still under the list, a list too long for the sheet
## scrolls, and replies that belong together can share one row that opens them. MIT License, Copyright (c) 2026
## Rekington. Docs: docs/talk_menu.md.
##
## The game's window (ui/dialogue_window.gd) is a sheet of 460 x 280 px with every reply in one plain box: past four or
## so the rest, Leave too, ran off its lower edge. Two patches (mod.json, optional) ask this part:
##   arrange(window, options) -> Array   _build_options: the rows to draw now. Afterwards the Back and Leave rows the
##                                       game just built are moved under the list (_settle), with their own clicks.
##   picked(window, id) -> bool          _on_option: true for a row of ours (a group, its Back): nothing is sent.
##
## A reply may carry `group` (the row it stands behind) and `group_line` (what the NPC says as it opens, on this screen
## only: nobody else hears a player browse). Groups are folded only when there are more than MAX_ROWS replies; a group
## with one reply left stays a plain reply, so nothing tells that the others are hidden. Replies from the game or another
## mod carry neither: they stay as they are, in their order, and scroll.
## The server still decides: it sends only what this player may pick, and checks every pick again.
## ESC and walking away work as in the game. Without the patches the window is the game's own.
## Engine.get_meta(&"hood_rp_talk_menu").

const META := &"hood_rp_talk_menu"
const MAX_ROWS := 4            # what fits under a line of one row: 34 px each, 6 between
const GROUP_PREFIX := "rp_talk_group:"
const BACK_ID := &"rp_talk_back"
const ROW_HEIGHT := 34.0     # dialogue_window.gd OPTION_HEIGHT
const BOTTOM := 2.0          # px left under the footer

var hood
var net: Node
var _all: Array = []         # the last replies the server sent
var _group := ""             # the group that is open, "" for the list itself
var _ours := false           # the window draws again for us, not for a new sheet
var _return_to := 0          # where the list stood when a group was opened
var _scroll_to := 0
var _test := false           # parts/selftest_talkmenu.gd


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return _test or (net != null and bool(net.active))


# ------------------------------------------------------------------ the rows (pure)

static func is_leave(option: Dictionary) -> bool:
	return String(option.get("id", "leave")) == "leave"


static func is_back(option: Dictionary) -> bool:
	return String(option.get("id", "")).ends_with("_back") or String(option.get("label", "")).to_lower() == "back"


## {rows, foot}: what the list shows with `group` open ("" the list itself), and what stands under it.
static func layout(options: Array, group: String) -> Dictionary:
	var rest: Array = []
	var backs: Array = []
	var leaves: Array = []
	for entry: Variant in options:
		if not entry is Dictionary:
			continue
		if is_leave(entry):
			leaves.append(entry)
		elif backs.is_empty() and is_back(entry):   # a second one stays in the list: nothing is ever dropped
			backs.append(entry)
		else:
			rest.append(entry)
	if group != "":
		var inside := rest.filter(func(o: Dictionary) -> bool: return String(o.get("group", "")) == group)
		return {"rows": inside, "foot": [{"id": BACK_ID, "label": "BACK"}] + leaves.slice(0, 1)}
	var rows: Array = rest
	if rest.size() > MAX_ROWS:
		var sizes := {}
		for o: Dictionary in rest:
			var g := String(o.get("group", ""))
			sizes[g] = int(sizes.get(g, 0)) + 1
		rows = []
		var folded := {}
		for o: Dictionary in rest:
			var g := String(o.get("group", ""))
			if g == "" or int(sizes[g]) < 2:
				rows.append(o)
				continue
			if not folded.has(g):
				folded[g] = {"id": StringName(GROUP_PREFIX + g), "label": g + "  >"}
				rows.append(folded[g])
			if bool(o.get("mark", false)):
				folded[g]["mark"] = true
	return {"rows": rows, "foot": backs + leaves.slice(0, 1)}


# ------------------------------------------------------------------ the window's patches

func arrange(window: Object, options: Array) -> Array:
	if not is_on() or not window is Node:
		return options
	if not _ours:
		_all = options.duplicate()
		_group = ""
		_scroll_to = 0
	_ours = false
	var out := layout(_all, _group)
	_settle.call_deferred(window, (out["foot"] as Array).size())
	return (out["rows"] as Array) + (out["foot"] as Array)


func picked(window: Object, id: StringName) -> bool:
	if not is_on() or not window is Node:
		return false
	if id == BACK_ID:
		_group = ""
		_scroll_to = _return_to
		_show(window, "")
		return true
	if not String(id).begins_with(GROUP_PREFIX):
		return false
	var scroll := _scroll_of(window)
	_return_to = scroll.scroll_vertical if scroll != null else 0
	_scroll_to = 0
	_group = String(id).trim_prefix(GROUP_PREFIX)
	var line := ""
	for o: Variant in _all:
		if o is Dictionary and String((o as Dictionary).get("group", "")) == _group and line == "":
			line = String((o as Dictionary).get("group_line", ""))
	_show(window, line)
	return true


## Draws the list again, here only. With a line: typed like any other, the replies after it.
func _show(window: Object, line: String) -> void:
	_ours = true
	if line == "":
		window.call(&"_build_options", _all)
		return
	window.call(&"_start_typing", line)
	window.call(&"_clear_options")
	window.set(&"_pending_options", _all)
	window.set(&"_options_shown", false)


# ------------------------------------------------------------------ the list and what stands under it

static func _scroll_of(window: Object) -> ScrollContainer:
	var box: Node = window.get(&"options_box")
	return box.get_parent() as ScrollContainer if box != null else null


## The scroll box round the game's own list, and the row under it. Made once per window.
static func _foot_of(window: Object) -> HBoxContainer:
	var box: Control = window.get(&"options_box")
	var scroll := _scroll_of(window)
	if scroll != null:
		return scroll.get_parent().get_node_or_null(^"RpTalkFoot") as HBoxContainer
	var parent := box.get_parent()
	var at := box.get_index()
	scroll = ScrollContainer.new()
	scroll.name = "RpTalkScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = box.size_flags_horizontal
	parent.add_child(scroll)
	parent.move_child(scroll, at)
	box.reparent(scroll, false)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var foot := HBoxContainer.new()
	foot.name = "RpTalkFoot"
	foot.add_theme_constant_override("separation", 8)
	parent.add_child(foot)
	parent.move_child(foot, at + 1)
	return foot


## The last `count` rows the game built go under the list; the list takes the height that is left.
func _settle(window: Object, count: int) -> void:
	if not is_instance_valid(window):
		return
	var box: Control = window.get(&"options_box")
	var foot := _foot_of(window)
	if box == null or foot == null:
		return
	for old: Node in foot.get_children():
		foot.remove_child(old)
		old.queue_free()
	var rows := box.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	for row: Control in rows.slice(rows.size() - mini(count, rows.size())):
		row.reparent(foot, false)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fit(window)
	await get_tree().process_frame   # the speech box has its size now
	if is_instance_valid(window) and is_instance_valid(foot):
		fit(window)
		var scroll := _scroll_of(window)
		if scroll != null and _scroll_to > 0:
			scroll.scroll_vertical = _scroll_to


## As tall as its rows, never past the sheet's lower edge with the footer still on it; at least one row.
static func fit(window: Object) -> void:
	var scroll := _scroll_of(window)
	var foot := _foot_of(window)
	var box: Control = window.get(&"options_box")
	var sheet := float((window.get(&"sheet_pixel_size") as Vector2i).y)
	var gap := float((scroll.get_parent() as Control).get_theme_constant(&"separation")) \
		if scroll.get_parent() is BoxContainer else 0.0
	var left := sheet - scroll.get_global_rect().position.y - ROW_HEIGHT - gap - BOTTOM
	foot.custom_minimum_size.y = ROW_HEIGHT
	scroll.custom_minimum_size.y = clampf(box.get_combined_minimum_size().y, 0.0, maxf(left, ROW_HEIGHT))
