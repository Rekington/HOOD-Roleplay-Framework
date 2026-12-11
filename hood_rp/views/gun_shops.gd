extends Node
## The gun dealers' shelves on this client (G6 playtest, Rekington 2026-12-11). By Rekington. All rights reserved (private test build, see LICENSE).
## Server: hood_rp_server modules/gun_markets.gd (gun_shop_locks), modules/careers.gd (shop_lock); layout in
## hood_rp_server data/weapon_licences.gd. The client only shows: the server refuses a sale by itself.
##
## Keeps the server's last `gun_shop_locks` {ok, legal_stock, illegal_stock, legal: {item: lock}, illegal: {item: lock}}
## (lock {reason, hint, needs}) and answers our game patches through Engine meta `hood_rp_gun_shops`:
##   legal_stock() -> Array                 patches/gun_shop_stock.gd (npc.gd shop_stock, gun_vendor): the legal shelf
##   is_locked(archetype, item) -> bool     patches/gun_shop_locked.gd (npc.gd shop_locked)
##   lock_hint(archetype, item, fallback)   mod.json shop_window.gd: the locked row's button ("NEEDS PISTOL LICENCE")
##   lock_line(archetype, item) -> String   mod.json shop_window.gd: added to the row's tooltip
## Asks `gun_shop_locks_get` when RP turns on and each time the game's shop window opens on a gun dealer; the server
## also pushes it when this player's licences change. A new answer while that window is open redraws it.

const META := &"hood_rp_gun_shops"
const SHOP_WINDOW := &"shop"
const LEGAL := &"gun_vendor"
const ILLEGAL := &"blackmarket_vendor"
const CHECK_EVERY := 0.3

var hood
var net: Node
var _locks := {}
var _was_open := false
var _check_in := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("gun_shop_locks", _on_locks)
	net.active_changed.connect(func(on: bool) -> void:
		_locks = {}
		if on:
			net.request("gun_shop_locks_get", {}))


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
	return "\n\n" + hood.t(reason) if reason != "" else ""


func _lock(archetype: StringName, item_id: StringName) -> Dictionary:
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


# ------------------------------------------------------------------ the shop window

func _on_locks(data: Variant) -> void:
	if not data is Dictionary:
		return
	_locks = (data as Dictionary).duplicate(true)
	var window := _gun_window()
	if window != null and window.has_method(&"_rebuild"):
		window.call(&"_rebuild")


## Asks for fresh locks each time the game's shop window opens on a gun dealer.
func _process(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = CHECK_EVERY
	var open := _gun_window() != null
	if open and not _was_open and net != null and net.active:
		net.request("gun_shop_locks_get", {})
	_was_open = open


## The game's shop window while it is open on a gun dealer, else null.
func _gun_window() -> Node:
	var window = UIManager.find_window(SHOP_WINDOW)
	if window == null or not is_instance_valid(window) or not bool(window.get(&"is_open")):
		return null
	var vendor = window.get(&"_vendor")
	if vendor == null or not is_instance_valid(vendor):
		return null
	var kind := StringName(String(vendor.get(&"archetype")))
	return window if kind == LEGAL or kind == ILLEGAL else null
