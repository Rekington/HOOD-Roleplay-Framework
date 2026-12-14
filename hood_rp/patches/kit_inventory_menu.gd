## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP kit (hood_rp mod.json, patches/kit_inventory_helpers.gd): on an RP server a right click over an item on
## the sheet (a pocket item, a Kit or Disguise slot) opens its menu instead of closing the window.
if is_open and event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT and __hood_rp_menu_click():
	accept_event()
	return
