## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP kit (hood_rp mod.json, views/kit.gd, docs/kit.md): while you are kitted the game's own wanted meter stays
## on, full, showing your suspicion level (J2), with the time before you may put your gear away under it (helper in
## patches/kit_hud_helpers.gd).
if __hood_rp_kit_wanted():
	return
