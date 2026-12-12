## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json): a gun dealer's row the local player has no licence for, or a skate shop board this
## character hasn't unlocked, is drawn locked (views/gun_shops.gd, from the server's gun_shop_locks and skate_locks).
## Only shows: the server refuses the sale itself. Otherwise the game's own lock (the heist upgrades) decides.
var __rpgl = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
if __rpgl != null and is_instance_valid(__rpgl) and (archetype == &"gun_vendor" or archetype == &"blackmarket_vendor" or archetype == &"skate_vendor") \
		and __rpgl.is_locked(archetype, item_id):
	return true
