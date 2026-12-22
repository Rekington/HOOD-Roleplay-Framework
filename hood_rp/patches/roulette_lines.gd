

## HOOD RP (hood_rp mod.json, roulette; it runs on the server too, which loads both mods): bets on the felt's lines on
## the game's own roulette table. The betting types are SirWiseKnight's (Better Casino), used with their permission.
## hood_rp_server modules/roulette.gd fills this in on the server, views/roulette.gd on a client, with what that server
## sent. Empty, the table is exactly the game's. MIT License, Copyright (c) 2026 Rekington.
const __HOOD_RP_LINES := 1
static var __hood_rp_lines: Dictionary = {}   # bet id -> {name, nums, pays, rect}


static func __hood_rp_set_lines(rows: Dictionary) -> void:
	var all := zones()
	for old: int in __hood_rp_lines:
		all.erase(old)
	__hood_rp_lines = rows
	for id: int in rows:
		all[id] = rows[id]["rect"]
