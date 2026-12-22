extends Node
## City bins and perfume, client side (server: modules/city_bins.gd, scent.gd; docs/city_bins.md). MIT, by Rekington.
## Asks only.
##
## - INTERACT (Z ring) with nobody in front, next to a bin of the round, empties it (Trash Collector on shift). The bar is
##   views/territory.gd's (`territory_step`); the pins come with the police markers.
## - Police app, "Lost and found": guns the collectors found. Take one at the bank; it becomes evidence.
## - Perfume: "Put on" in a pocket item's right click menu (patches/kit_inventory_helpers.gd asks menu_entries).

const META := &"hood_rp_city_bins"
const REACH := 5.0            # metres from the bin's middle; the server measures to its side
const ASK_EVERY_MS := 5000
const PERFUME := &"hood_rp_perfume"
## Equal to hood_rp_server modules/scent.gd ITEM_FIELDS.
const PERFUME_FIELDS := {"display_name": "Perfume", "description": "One bottle, one evening. People notice.", "category": 5,
	"max_stack": 5, "sell_value": 10, "buy_price": 40, "illegal": false, "is_scrappable": false,
	"tint": Color(0.86, 0.55, 0.66), "icon_shape": 0, "mesh_kind": 1, "mesh_size": Vector3(0.05, 0.1, 0.03)}

var hood
var net: Node
var _round: Array = []
var _lost: Array = []
var _asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	if not ItemDB.has_item(PERFUME):
		hood.items.create(PERFUME, PERFUME_FIELDS, "hood_rp")
	var item := ItemDB.get_item(PERFUME)
	var picture := _picture(String(PERFUME))
	if item != null and picture != null:
		item.icon = picture
	Engine.set_meta(META, self)
	net.on("city_bins_state", func(d: Variant) -> void:
		if d is Dictionary and (d as Dictionary).get("round") is Array:
			_round = d["round"])
	net.on("city_bins_lost", func(d: Variant) -> void:
		if d is Dictionary and (d as Dictionary).get("rows") is Array:
			_lost = d["rows"])
	net.on("trash_shift_state", _on_shift)
	net.active_changed.connect(func(_on: bool) -> void:
		_round = []
		_lost = [])
	_register.call_deferred()   # the other views load after this one


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _register() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object:
		(menu as Object).call(&"on_no_target", "city_bins", _on_z, _at_bin)
	var police: Variant = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	if police is Object:
		(police as Object).call(&"add_section", "lost_found", "Lost and found", lost_rows)


func _on_shift(d: Variant) -> void:
	if not d is Dictionary:
		return
	if not bool((d as Dictionary).get("on", false)):
		_round = []
	elif net.feature_on("city_bins"):
		net.request("city_bins", {"op": "state"})


func _on_z() -> bool:
	if not _at_bin():
		return false
	net.request("city_bins", {"op": "empty"})
	return true


func _at_bin() -> bool:
	var me: Variant = UIManager.local_player
	if _round.is_empty() or not net.active or not net.feature_on("city_bins") or not is_instance_valid(me) or not me is Node3D:
		return false
	var here: Vector3 = (me as Node3D).global_position
	return _round.any(func(at: Variant) -> bool:
		return at is Array and (at as Array).size() == 3 and here.distance_to(Vector3(at[0], at[1], at[2])) <= REACH)


## The Police app's rows (views/police.gd add_section). Asks for the list while the app shows it.
func lost_rows() -> Array:
	if not net.active or not net.feature_on("city_bins"):
		return []
	var now := Time.get_ticks_msec()
	if now - _asked_ms > ASK_EVERY_MS:
		_asked_ms = now
		net.request("city_bins", {"op": "lost"})
	return _lost.map(func(row: Dictionary) -> Dictionary:
		return {"title": String(row.get("name", "")), "value": hood.t("Take"), "colour": Color(0.36, 0.86, 0.46),
			"detail": "%s. %s" % [hood.t(String(row.get("serial", ""))),
				String(hood.t("Found in a bin, %s")) % String(row.get("where", ""))],
			"action": _take.bind(String(row.get("id", "")))})


func _take(id: String) -> void:
	net.request("city_bins", {"op": "take", "id": id})


## patches/kit_inventory_helpers.gd: what a right click on this pocket item gets on top, [[label, Callable]].
func menu_entries(_index: int, id: StringName) -> Array:
	if String(id) != String(PERFUME) or not net.active or not net.feature_on("scent"):
		return []
	return [["Put on", func() -> void: net.request("scent", {"op": "wear"})]]


## As parts/net_items.gd: drawn by tools/make_item_icons.py, read as bytes.
func _picture(id: String) -> Texture2D:
	var path: String = (get_script() as Script).resource_path.get_base_dir().get_base_dir() \
		.path_join("assets/items/%s.png" % id)
	var image := Image.new()
	if not FileAccess.file_exists(path) or image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return ImageTexture.create_from_image(image)
