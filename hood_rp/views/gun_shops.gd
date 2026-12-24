extends Node
## The gun dealers' shelves on this client (G6 playtest, Rekington 2026-12-11). MIT, by Rekington.
## Server: hood_rp_server modules/gun_markets.gd (gun_shop_locks), modules/careers.gd (shop_lock); layout in
## hood_rp_server data/weapon_licences.gd. The client only shows: the server refuses a sale by itself.
##
## Keeps the server's last `gun_shop_locks` {ok, legal_stock, illegal_stock, legal: {item: lock}, illegal: {item: lock},
## prices: {item: dollars}} (lock {reason, hint, needs}; prices: the underground dealer's, J35) and answers our game patches through Engine meta `hood_rp_gun_shops`:
##   legal_stock() -> Array                 patches/gun_shop_stock.gd (npc.gd shop_stock, gun_vendor): the legal shelf
##   is_locked(archetype, item) -> bool     patches/gun_shop_locked.gd (npc.gd shop_locked)
##   lock_hint(archetype, item, fallback)   mod.json shop_window.gd: the locked row's button ("NEEDS PISTOL LICENCE")
##   lock_line(archetype, item) -> String   mod.json shop_window.gd: added to the row's tooltip
##   note_on(box, archetype, item)          mod.json shop_window.gd: a line under the price (`notes`: a lockpick needs a licence for doors)
##   note_cart(archetype, item)             patches/lockpick_cart_note.gd: the same as it goes in the cart
##   black_price(item) -> int               patches/black_price.gd (npc.gd price_of): the RP price, 0 = the game's
## Asks `gun_shop_locks_get` when RP turns on and each time the game's shop window opens on a gun dealer; the server
## also pushes it when this player's licences change. A new answer while that window is open redraws it.
##
## The skate shop (H5, v0.2.107 playtest; server hood_rp_server modules/skate.gd): the server's `skate_locks` {ok,
## order, prices, unlocks, owned, locked: {board: lock}, ride: {board: refusal}} drives the same locked rows
## ("UNLOCK $25,000") on the skate_vendor, and also:
##   skate_price(item) -> int               patches/skate_price.gd (npc.gd price_of): the RP price, 0 = the game's
##   skate_ride_block(item) -> String       patches/skate_ride_block.gd (skate_controller.gd handle_use): why this
##                                          board can't be ridden yet, "" = ride
## Asked on `skate_locks_get` when RP turns on and each time the shop window opens on the skate shop; pushed again
## after an unlock at the counter.

const META := &"hood_rp_gun_shops"
const SHOP_WINDOW := &"shop"
const LEGAL := &"gun_vendor"
const ILLEGAL := &"blackmarket_vendor"
const SKATE := &"skate_vendor"
const CHECK_EVERY := 0.3

var hood
var net: Node
var _locks := {}
var _skate := {}
var _was_open := false
var _check_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("gun_shop_locks", _on_locks)
	net.on("skate_locks", _on_skate)
	net.active_changed.connect(func(on: bool) -> void:
		_locks = {}
		_skate = {}
		if on:
			net.request("gun_shop_locks_get", {})
			net.request("skate_locks_get", {}))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for the patches

func legal_stock() -> Array:
	if not _usable():
		return []
	var stock: Variant = _locks.get("legal_stock", [])
	return (stock as Array) if stock is Array else []


func is_locked(archetype: StringName, item_id: StringName) -> bool:
	return not _lock(archetype, item_id).is_empty()


func lock_hint(archetype: StringName, item_id: StringName, fallback: String) -> String:
	var lock := _lock(archetype, item_id)
	var hint := String(lock.get("hint", ""))
	return hood.t(hint) if hint != "" else fallback


func lock_line(archetype: StringName, item_id: StringName) -> String:
	var reason := String(_lock(archetype, item_id).get("reason", ""))
	var words := String(_note(archetype, item_id).get("text", ""))
	return ("\n\n" + hood.t(reason) if reason != "" else "") + ("\n\n" + words if words != "" else "")


## What to know before buying this from the black market dealer (a lockpick: doors are for Locksmiths), {} = nothing.
func _note(archetype: StringName, item_id: StringName) -> Dictionary:
	if archetype != ILLEGAL or not _usable():
		return {}
	var notes: Variant = _locks.get("notes", {})
	var row: Variant = (notes as Dictionary).get(String(item_id)) if notes is Dictionary else null
	return row if row is Dictionary else {}


## The short line under the price on the item's card.
func note_on(box: Control, archetype: StringName, item_id: StringName) -> void:
	var words := String(_note(archetype, item_id).get("short", ""))
	if words == "":
		return
	var line := Label.new()
	line.name = "RpNote"
	line.text = words
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 10)
	line.add_theme_color_override("font_color", UITheme.ERROR)
	box.add_child(line)


## The whole line on the screen as it goes in the cart.
func note_cart(archetype: StringName, item_id: StringName) -> void:
	var words := String(_note(archetype, item_id).get("text", ""))
	if words != "":
		UIManager.toast(words, UIManager.ToastKind.WARN, 6.0)


## The underground dealer's price the server sent (also while gun_markets is off and careers keeps the prices).
func black_price(item_id: StringName) -> int:
	if net == null or not net.active:
		return 0
	var prices: Variant = _locks.get("prices", {})
	return int((prices as Dictionary).get(String(item_id), 0)) if prices is Dictionary else 0


func skate_price(item_id: StringName) -> int:
	if not _skate_usable():
		return 0
	var prices: Variant = _skate.get("prices", {})
	return int((prices as Dictionary).get(String(item_id), 0)) if prices is Dictionary else 0


func skate_ride_block(item_id: StringName) -> String:
	if not _skate_usable():
		return ""
	var rows: Variant = _skate.get("ride", {})
	var why := String((rows as Dictionary).get(String(item_id), "")) if rows is Dictionary else ""
	return hood.t(why) if why != "" else ""


func _lock(archetype: StringName, item_id: StringName) -> Dictionary:
	if archetype == SKATE:
		if not _skate_usable():
			return {}
		var boards: Variant = _skate.get("locked", {})
		var row: Variant = (boards as Dictionary).get(String(item_id)) if boards is Dictionary else null
		return row if row is Dictionary else {}
	if not _usable():
		return {}
	var side := "legal" if archetype == LEGAL else ("illegal" if archetype == ILLEGAL else "")
	if side == "":
		return {}
	var rows: Variant = _locks.get(side, {})
	var lock: Variant = (rows as Dictionary).get(String(item_id)) if rows is Dictionary else null
	return lock if lock is Dictionary else {}


func _usable() -> bool:
	return net != null and net.active and bool(_locks.get("ok", false))


func _skate_usable() -> bool:
	return net != null and net.active and bool(_skate.get("ok", false))


# ------------------------------------------------------------------ the shop window

func _on_locks(data: Variant) -> void:
	if not data is Dictionary:
		return
	_locks = (data as Dictionary).duplicate(true)
	_redraw()


func _on_skate(data: Variant) -> void:
	if not data is Dictionary:
		return
	_skate = (data as Dictionary).duplicate(true)
	_redraw()


func _redraw() -> void:
	var window := _gun_window()
	if window != null and window.has_method(&"_rebuild"):
		window.call(&"_rebuild")


## Asks for fresh locks each time the game's shop window opens on a gun dealer or the skate shop.
func _process(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = CHECK_EVERY
	var window := _gun_window()
	var open := window != null
	if open and not _was_open and net != null and net.active:
		var vendor = window.get(&"_vendor")
		if StringName(String(vendor.get(&"archetype"))) == SKATE:
			net.request("skate_locks_get", {})
		else:
			net.request("gun_shop_locks_get", {})
	_was_open = open


## The game's shop window while it is open on a gun dealer or the skate shop, else null.
func _gun_window() -> Node:
	var window = UIManager.find_window(SHOP_WINDOW)
	if window == null or not is_instance_valid(window) or not bool(window.get(&"is_open")):
		return null
	var vendor = window.get(&"_vendor")
	if vendor == null or not is_instance_valid(vendor):
		return null
	var kind := StringName(String(vendor.get(&"archetype")))
	return window if kind == LEGAL or kind == ILLEGAL or kind == SKATE else null
