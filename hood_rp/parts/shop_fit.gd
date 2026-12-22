extends Node
## Fitting out a shop (feature `shop_fit`): which shops this player may build in, as the server tells it, for the patches of
## build mode. MIT License, Copyright (c) 2026 Rekington. See docs/shop_network.md.
##
## Nothing is decided here: the server checks every piece again (modules/shop_fit.gd).
##   meta hood_rp_shop_fit       [business ids]: patches/business_no_rebuild.gd opens their build zones
##   meta hood_rp_shop_fit_here  [item ids] while the player stands in one of them: the bag and the aim of build mode show
##                               only those

const SHOPS := &"hood_rp_shop_fit"
const HERE := &"hood_rp_shop_fit_here"
const EVERY := 0.4

var net: Node
var _items: Array = []
var _left := 0.0


func setup(_api, net_in: Node) -> void:
	net = net_in
	net.on("shop_fit", _on_told)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_forget())
	_forget()


func _exit_tree() -> void:
	_forget()


func _forget() -> void:
	_items = []
	for key: StringName in [SHOPS, HERE]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)


func _on_told(data: Variant) -> void:
	if not data is Dictionary or not data.get("shops") is Array or not data.get("items") is Array:
		return
	_items = data["items"]
	if (data["shops"] as Array).is_empty():
		_forget()
	else:
		Engine.set_meta(SHOPS, data["shops"])
	_left = 0.0


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = EVERY
	var here: bool = Engine.has_meta(SHOPS) and _in_my_shop(Engine.get_meta(SHOPS))
	if here and not Engine.has_meta(HERE):
		Engine.set_meta(HERE, _items)
	elif not here and Engine.has_meta(HERE):
		Engine.remove_meta(HERE)


func _in_my_shop(shops: Array) -> bool:
	var me: Variant = UIManager.local_player
	if me == null or not is_instance_valid(me) or not (me as Node).is_inside_tree():
		return false
	var point: Vector3 = (me as Node3D).global_position + Vector3.UP * 0.9
	for node: Node in get_tree().get_nodes_in_group(ApartmentZone.GROUP):
		var zone := node as ApartmentZone
		if zone != null and zone.business_id != &"" and shops.has(String(zone.business_id)) and zone.contains_point(point):
			return true
	return false
