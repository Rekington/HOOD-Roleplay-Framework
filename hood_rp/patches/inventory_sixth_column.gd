## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP sixth column (J82, docs/inventory_columns.md): the pockets sheet gets one more column at the game's own slot
## size and spacing. Before the game sizes its sheet (_setup_world_sheet, right after this): the bag grid goes to
## HOTBAR_SIZE columns (the hotbar row is an HBox and takes the sixth slot by itself), the sheet texture grows by one
## slot plus one gap per added column, and the sheet on screen grows by the same share so nothing is squashed. The
## game's size is kept in meta hood_rp_sheet_px0 for the storage sheet beside it, which stays as it was.
if grid != null and grid.columns > 0 and grid.columns < Inventory.HOTBAR_SIZE and not has_meta(&"hood_rp_sheet_px0"):
	var __ic_add := Inventory.HOTBAR_SIZE - grid.columns
	var __ic_slot := 0.0
	var __ic_scene: Variant = load(SLOT_SCENE)
	if __ic_scene is PackedScene:
		var __ic_probe: Node = (__ic_scene as PackedScene).instantiate()
		if __ic_probe is Control:
			__ic_slot = (__ic_probe as Control).custom_minimum_size.x
		__ic_probe.free()
	if __ic_slot <= 0.0:
		__ic_slot = 58.0
	var __ic_gap := grid.get_theme_constant(&"h_separation")
	if quickbar != null:
		__ic_gap = maxi(__ic_gap, quickbar.get_theme_constant(&"separation"))
	var __ic_grow := ceili(__ic_slot + float(maxi(__ic_gap, 0))) * __ic_add
	set_meta(&"hood_rp_sheet_px0", sheet_pixel_size)
	set_meta(&"hood_rp_sheet_grow", __ic_grow)
	grid.columns = Inventory.HOTBAR_SIZE
	var __ic_face := get_node_or_null(^"%SheetFace") as Control
	if __ic_face != null and sheet_pixel_size.x > 0:
		__ic_face.offset_right += float(__ic_grow) * (__ic_face.offset_right - __ic_face.offset_left) \
			/ float(sheet_pixel_size.x)
	sheet_pixel_size.x += __ic_grow
