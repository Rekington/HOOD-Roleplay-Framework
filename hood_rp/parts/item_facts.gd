extends Node
## Item facts on this client: HOOD RP's lines for an item (serial and registered owner, phone number, police city gear,
## the coin a miner mines...), green for facts and legal, red for whatever makes it illegal. MIT License, Copyright
## (c) 2026 Rekington. Server: hood_rp_server modules/item_facts.gd. Docs: docs/item_facts.md.
##
## The server decides every line, legal or illegal included (the same rule a police search uses). This node only asks
## (item_facts {items: [{id, serial}]}), keeps the answers CACHE_MS (an older answer still shows while a new one is
## asked for), and draws them. It never works out legality itself.
##
## Where they show:
##   - the game's item tooltip (ui/item_tooltip.gd), one line each under the game's own lines: patches
##     item_facts_tip_note.gd (prepended to present: notes the item and its inventory row) and item_facts_tip_lines.gd
##     (prepended to _fit: puts our lines in before the tooltip sizes itself). Only for a hover that gives the row
##     (pockets, storage, vault bags): without the row the serial is not known, so nothing is shown rather than a guess.
##   - the look prompt of an item lying in the world (ItemPickup): patches/item_facts_prompt.gd, prepended to
##     world_prompt.gd track, fills the prompt's empty detail line (the facts) and status line (the verdict, green or
##     red) through prompt_lines(target_id). A prompt that already has a detail or status (a mounted printer or miner,
##     a door, a car) is left alone.
## Off an RP server nothing shows.
##
## Engine meta `hood_rp_item_facts` is this node: note(item, amount, row), decorate(tip), prompt_lines(target_id),
## lines_of(id, serial) (cached lines or [], asks when missing or old).
##
## Game pieces used: ItemTooltip (its first child, the VBoxContainer of lines), UIManager.item_tip_visible,
## show_item_tip, UITheme (make_label, FONT_SM, GOOD, ERROR, TEXT_DIM), ItemPickup (item_id, instance_state).

const META := &"hood_rp_item_facts"
const NODE_NAME := "HoodRpItemFacts"
const SERIAL_KEY := "uses"
const CACHE_MS := 15000        # an answer is fresh this long; older ones still show while a new one is asked for
const ASK_AGAIN_MS := 2000     # the same item is not asked for again within this, answered or not
const MAX_BATCH := 16          # hood_rp_server item_facts.gd MAX_ITEMS
const CHECKING := "Checking records..."

var hood
var net: Node
var _cache := {}       # "id|serial" -> {lines: Array, at: ticks ms}
var _asked := {}       # "id|serial" -> ticks ms asked
var _queue: Array = []  # [{id, serial}] to send at the end of the frame
var _flush_queued := false
var _item = null       # what the tooltip shows now (note())
var _amount := 1
var _row := {}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("item_facts_result", _on_result)
	net.active_changed.connect(func(_on: bool) -> void:
		_cache.clear()
		_asked.clear())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


static func key_of(id: String, serial: int) -> String:
	return "%s|%d" % [id, serial]


## The serial of an inventory row or pickup state: its "uses" field, 0 when none.
static func serial_of(state: Variant) -> int:
	if not state is Dictionary:
		return 0
	var v: Variant = (state as Dictionary).get(SERIAL_KEY)
	return int(v) if v is int or v is float else 0


# ------------------------------------------------------------------ the cache

## The server's lines for this item ([{t, bad}]), [] while unknown. Asks when missing or older than CACHE_MS.
func lines_of(id: String, serial: int) -> Array:
	if id == "" or net == null or not net.active:
		return []
	var key := key_of(id, serial)
	var hit: Dictionary = _cache.get(key, {})
	var now := Time.get_ticks_msec()
	if hit.is_empty() or now - int(hit.get("at", 0)) > CACHE_MS:
		_ask(id, serial, key, now)
	return hit.get("lines", []) if not hit.is_empty() else []


## True while an answer for this item is awaited and nothing is cached yet.
func waiting(id: String, serial: int) -> bool:
	var key := key_of(id, serial)
	return not _cache.has(key) and _asked.has(key)


func _ask(id: String, serial: int, key: String, now: int) -> void:
	if now - int(_asked.get(key, -ASK_AGAIN_MS - 1)) <= ASK_AGAIN_MS:
		return
	_asked[key] = now
	_queue.append({"id": id, "serial": serial})
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	while not _queue.is_empty():
		var batch := _queue.slice(0, MAX_BATCH)
		_queue = _queue.slice(MAX_BATCH)
		net.request("item_facts", {"items": batch})


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var now := Time.get_ticks_msec()
	var refresh := false
	for one: Variant in (data as Dictionary).get("items", []):
		if not one is Dictionary:
			continue
		var d := one as Dictionary
		var lines: Array = []
		for l: Variant in d.get("lines", []):
			if l is Dictionary:
				lines.append({"t": String((l as Dictionary).get("t", "")), "bad": bool((l as Dictionary).get("bad", false))})
		var key := key_of(String(d.get("id", "")), int(d.get("serial", 0)))
		# `far`: nothing read yet, so ask again soon: the player may pick it up
		_cache[key] = {"lines": lines, "at": now - (CACHE_MS - ASK_AGAIN_MS if bool(d.get("far", false)) else 0)}
		if _item != null and key == key_of(String(_item.id), serial_of(_row)):
			refresh = true
	if refresh and UIManager != null and UIManager.item_tip_visible():
		UIManager.show_item_tip(_item, _amount, _row)   # the same item: the game refreshes it without a new pop


# ------------------------------------------------------------------ the tooltip (patches/item_facts_tip_*.gd)

## ItemTooltip.present was called with this (patches/item_facts_tip_note.gd).
func note(item: Variant, amount: Variant, row: Variant) -> void:
	_item = item if item is ItemData else null
	_amount = int(amount) if amount is int else 1
	_row = (row as Dictionary) if row is Dictionary else {}


## Our lines into the tooltip, just before it sizes itself (patches/item_facts_tip_lines.gd).
func decorate(tip: Control) -> void:
	var box := _facts_box(tip)
	if box == null:
		return
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	box.visible = false
	if _item == null or _row.is_empty() or net == null or not net.active:
		return
	var id := String(_item.id)
	var serial := serial_of(_row)
	var lines := lines_of(id, serial)
	if lines.is_empty():
		if not waiting(id, serial):
			return
		lines = [{"t": CHECKING, "bad": false, "dim": true}]
	for l: Dictionary in lines:
		var colour: Color = UITheme.TEXT_DIM if bool(l.get("dim", false)) \
			else (UITheme.ERROR if bool(l.get("bad", false)) else UITheme.GOOD)
		var label := UITheme.make_label(String(l.get("t", "")), UITheme.FONT_SM, colour)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
	box.visible = true


## Our VBoxContainer at the end of the tooltip's own list of lines, made once.
func _facts_box(tip: Control) -> VBoxContainer:
	if tip == null or not is_instance_valid(tip) or tip.get_child_count() == 0:
		return null
	var lines_box := tip.get_child(0) as VBoxContainer
	if lines_box == null:
		return null
	var mine := lines_box.get_node_or_null(NODE_NAME) as VBoxContainer
	if mine == null:
		mine = VBoxContainer.new()
		mine.name = NODE_NAME
		mine.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mine.add_theme_constant_override("separation", 1)
		lines_box.add_child(mine)
	elif mine.get_index() != lines_box.get_child_count() - 1:
		lines_box.move_child(mine, -1)
	return mine


# ------------------------------------------------------------------ the look prompt (patches/item_facts_prompt.gd)

## [detail, status, status colour] for a look prompt at an item lying in the world, or [] for anything else or while
## its lines are not known yet. detail: the facts; status: the verdict (red when any line is red).
func prompt_lines(target_id: int) -> Array:
	if target_id == 0 or net == null or not net.active:
		return []
	var target: Object = instance_from_id(target_id)
	if target == null or not target is ItemPickup:
		return []
	var pickup := target as ItemPickup
	if pickup.item_id == &"":
		return []
	var lines := lines_of(String(pickup.item_id), serial_of(pickup.instance_state))
	var out := split_for_prompt(lines)
	var rigs: Variant = Engine.get_meta(&"hood_rp_rigs") if Engine.has_meta(&"hood_rp_rigs") else null
	var hint := String((rigs as Object).call(&"hint", pickup)) if rigs is Object and is_instance_valid(rigs) else ""   # a rack rig: what O does
	if hint == "":
		return out
	if out.is_empty():
		out = ["", "", UITheme.GOOD]
	out[0] = hint if String(out[0]) == "" else "%s  ·  %s" % [out[0], hint]
	return out


## The prompt's two lines from the server's lines: facts joined in the detail line, the verdict ("Legal..." or every
## red "Illegal:" / "Black Market only" line) in the status line, red if any line is red. [] for no lines.
static func split_for_prompt(lines: Array) -> Array:
	if lines.is_empty():
		return []
	var facts := PackedStringArray()
	var verdict := PackedStringArray()
	var bad := false
	for l: Variant in lines:
		if not l is Dictionary:
			continue
		var t := String((l as Dictionary).get("t", ""))
		var is_bad := bool((l as Dictionary).get("bad", false))
		bad = bad or is_bad
		if t.begins_with("Legal") or t.begins_with("Illegal:") or t == "Black Market only":
			verdict.append(t)
		else:
			facts.append(t)
	return ["  ·  ".join(facts), "  ·  ".join(verdict), UITheme.ERROR if bad else UITheme.GOOD]
