## HOOD RP (hood_rp mod.json, roulette): a line bet under the cursor comes before the number boxes it lies on
## (patches/roulette_lines.gd). Betting types by SirWiseKnight. MIT License, Copyright (c) 2026 Rekington.
for __rpl_id: int in __hood_rp_lines:
	if (__hood_rp_lines[__rpl_id]["rect"] as Rect2).has_point(xz):
		return __rpl_id
