## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP sixth column (J82, docs/inventory_columns.md; hood_rp mod.json, runs on the server too): the player's own
## pockets are rows of HOTBAR_SIZE (6, patched from 5), so the game's 5 x 4 = 20 becomes 6 x 4 = 24. Only the player
## body's inventory (its parent has enter_inventory_view); storage, cars, NPC loot and every shared inventory keep
## their own size. A count that already fits whole rows of HOTBAR_SIZE is left alone.
if not shared and HOTBAR_SIZE > 5 and slot_count % HOTBAR_SIZE != 0 and get_parent() != null \
		and get_parent().has_method(&"enter_inventory_view"):
	slot_count = ceili(float(slot_count) / 5.0) * HOTBAR_SIZE
