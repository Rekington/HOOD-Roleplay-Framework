extends Node
## Tester checks for the sixth inventory column (J82; patches/inventory_sixth_column*.gd, server
## modules/inventory_columns.gd, docs/inventory_columns.md), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Same shape as parts/selftest_clothing.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks:
##   invcols_engine   (both) inventory_columns_selftest: the server's engine checks all pass (hotbar_six, pockets_24,
##                    select_six, remap_places, remap_once, remap_marked, remap_overflow, save_marker).
##   invcols_layout   (both) this client's hotbar is 6 wide and its pockets, as the server sent them, are 6 x 4 = 24.
##   invcols_hud      (both) the HUD hotbar shows 6 cells.
##   invcols_window   (both) the inventory sheet's bag grid is 6 columns, the sheet grew by exactly one slot column
##                    (meta hood_rp_sheet_grow) and the storage sheet keeps the game's size.
##   invcols_select6  (both) selecting hotbar slot 6 (index 5) sticks: the server does not pull it back to slot 5;
##                    the selection is put back after.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["invcols_engine", "invcols_layout", "invcols_hud", "invcols_window", "invcols_select6"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ENGINE_CHECKS := ["hotbar_six", "pockets_24", "select_six", "remap_places", "remap_once", "remap_marked",
	"remap_overflow", "save_marker"]
const COLUMNS := 6
const POCKETS := 24
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every inventory_columns_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("inventory_columns_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"invcols_engine":
			return await _check_engine()
		"invcols_layout":
			return _check_layout()
		"invcols_hud":
			return _check_hud()
		"invcols_window":
			return _check_window()
		"invcols_select6":
			return await _check_select6()
	return _fail("no inventory column check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("inventory_columns_selftest", {}):
		return _fail("could not ask inventory_columns_selftest (RP not active)")
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() == since:
		return _fail("no inventory_columns_selftest_result within %.0f s (server without modules/inventory_columns.gd?)"
			% WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's inventory column checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_layout() -> Dictionary:
	if Inventory.HOTBAR_SIZE != COLUMNS:
		return _fail("this client's hotbar is %d wide (patch const HOTBAR_SIZE not live)" % Inventory.HOTBAR_SIZE)
	var inv := _inventory()
	if inv == null:
		return _fail("no local player inventory")
	if inv.slots.size() != POCKETS:
		return _fail("the pockets have %d slots here (want %d)" % [inv.slots.size(), POCKETS])
	return _pass("hotbar 6, pockets %d slots (6 x 4)" % inv.slots.size())


func _check_hud() -> Dictionary:
	var hud: Node = UIManager.hud_node()
	if hud == null:
		return _skip("no HUD")
	var bar := hud.get(&"hotbar") as Node
	if bar == null:
		return _fail("the HUD has no hotbar")
	var cells := bar.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	if cells != COLUMNS:
		return _fail("the HUD hotbar shows %d cells (want %d)" % [cells, COLUMNS])
	return _pass("the HUD hotbar shows %d cells" % cells)


func _check_window() -> Dictionary:
	var sheet: Node = UIManager.find_window(&"inventory")
	if sheet == null:
		return _skip("no inventory window")
	var grid := sheet.get(&"grid") as GridContainer
	if grid == null or grid.columns != COLUMNS:
		return _fail("the bag grid has %s columns (want %d)" % [str(grid.columns) if grid != null else "no", COLUMNS])
	if not sheet.has_meta(&"hood_rp_sheet_px0"):
		return _fail("the sheet was not widened (patches/inventory_sixth_column.gd not live)")
	var was: Vector2i = sheet.get_meta(&"hood_rp_sheet_px0")
	var grow := int(sheet.get_meta(&"hood_rp_sheet_grow", 0))
	var now: Vector2i = sheet.get(&"sheet_pixel_size")
	if grow <= 0 or now.x != was.x + grow or now.y != was.y:
		return _fail("the sheet is %s, the game's %s, grown by %d" % [str(now), str(was), grow])
	var box: Variant = sheet.get(&"_box")
	if box != null and is_instance_valid(box) and box.get(&"_pixel_size") != was:
		return _fail("the storage sheet is %s, not the game's %s" % [str(box.get(&"_pixel_size")), str(was)])
	return _pass("6 columns; sheet %d to %d px wide (one column of %d), storage sheet as the game's" %
		[was.x, now.x, grow], {"was": str(was), "now": str(now)})


func _check_select6() -> Dictionary:
	var inv := _inventory()
	if inv == null:
		return _fail("no local player inventory")
	var before := inv.selected_index
	inv.request_select(COLUMNS - 1)
	await get_tree().create_timer(1.5, true, false, true).timeout
	var got := inv.selected_index
	inv.request_select(before)
	await get_tree().create_timer(0.5, true, false, true).timeout
	if got != COLUMNS - 1:
		return _fail("hotbar slot 6 selected, then index %d (want %d)" % [got, COLUMNS - 1])
	return _pass("hotbar slot 6 stays selected; back to slot %d" % (inv.selected_index + 1))


func _inventory() -> Inventory:
	var player := UIManager.local_player as Player
	return player.inventory if player != null and is_instance_valid(player) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
