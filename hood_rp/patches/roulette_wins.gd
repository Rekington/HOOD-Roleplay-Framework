## HOOD RP (hood_rp mod.json, roulette): whether a line bet wins on a number (patches/roulette_lines.gd). Betting types
## by SirWiseKnight. MIT License, Copyright (c) 2026 Rekington.
if __hood_rp_lines.has(id):
	return (__hood_rp_lines[id]["nums"] as Array).has(n)
