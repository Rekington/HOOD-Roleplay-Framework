extends Node
## The home network's items on this client (hood_rp/net_item.gd, an equal copy of the server's data/net_item.gd). Always
## registered, as the server does, so placed boxes and saved pockets are known. What is done with them is
## parts/net_world.gd. MIT License, Copyright (c) 2026 Rekington. See docs/home_network.md.
##
## While the server has `managed_boxes` on, plain boxes are cheap here too, as they are there, and a managed box that goes in the
## cart of a shop says that it has to be set up by hand (patches/net_managed_warn.gd asks warn_managed()).

const META := &"hood_rp_net_items"
const FEATURE := "managed_boxes"

var NetItem: GDScript
var net: Node
var hood


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	NetItem = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("net_item.gd"))
	if NetItem == null:
		return
	NetItem.register(hood, "hood_rp")
	for id: String in NetItem.BOXES.keys() + NetItem.PARTS.keys() + NetItem.RACKS.keys() + ["hood_rp_tunnel"]:   # the last one: computer/computer_item.gd
		var item := ItemDB.get_item(StringName(id))
		var picture := _picture(id)
		if item != null and picture != null:
			item.icon = picture
	Engine.set_meta(META, self)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			NetItem.price_boxes(_managed()))
	net.active_changed.connect(func(_on: bool) -> void: NetItem.price_boxes(_managed()))   # another server: the prices as they came


func _managed() -> bool:
	return net.feature_on("home_network") and net.feature_on("managed_networks") and net.feature_on(FEATURE)


## The words for this item in a shop's cart, "" for anything that needs no setting up.
func warning_for(item_id: Variant) -> String:
	return String(NetItem.WARNING) if NetItem != null and _managed() and bool(NetItem.is_managed(item_id)) else ""


func warn_managed(item_id: Variant) -> void:
	var words := warning_for(item_id)
	if words != "":
		UIManager.toast(hood.t(words), UIManager.ToastKind.WARN, 6.0)


## An item's inventory picture, drawn from its own shape (tools/make_item_icons.py). Without the file the game draws its
## plain coloured shape, as for any item with no picture. Read as bytes: mods have no import step.
func _picture(id: String) -> Texture2D:
	var path: String = (get_script() as Script).resource_path.get_base_dir().get_base_dir() \
		.path_join("assets/items/%s.png" % id)
	var image := Image.new()
	if not FileAccess.file_exists(path) or image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return ImageTexture.create_from_image(image)
