extends Node
## Every item of ours gets its own inventory picture and its own model (docs/item_looks.md). Client only, looks only.
## MIT License, Copyright (c) 2026 Rekington.
##
## The items are registered by the parts and views that use them, many after this one: so the pass runs once, when all of
## them are set up. A picture is assets/items/<item id>.png, the models are ../item_looks.gd. A new item needs a drawing in
## tools/make_item_icons.py and nothing here.

const PREFIX := "hood_rp_"

var models := 0     # how many items have a model of ours (parts/selftest_itemlooks.gd)
var pictures := 0
var looks: RefCounted


func setup(_hood, _net: Node) -> void:
	_dress.call_deferred()


func _dress() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	looks = load(dir.path_join("item_looks.gd")).new()
	models = looks.dress(true)
	for key: Variant in ItemDB.items:
		if not String(key).begins_with(PREFIX):
			continue
		var item := ItemDB.get_item(StringName(String(key)))
		var picture := _picture(dir.path_join("assets/items/%s.png" % String(key)))
		if item != null and picture != null:
			item.icon = picture
			pictures += 1


## Read as bytes: mods have no import step.
func _picture(path: String) -> Texture2D:
	var image := Image.new()
	if not FileAccess.file_exists(path) or image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return ImageTexture.create_from_image(image)
