extends RefCounted
## What a Rack Rig is: the three empty frames, which parts go in each, what the parts make of it, what it earns and how machines that
## stand together share. Keep the two copies equal: hood_rp/rig_rules.gd and hood_rp_server/data/rig_rules.gd. Nothing here knows of a
## player, a rack or the store. MIT License, Copyright (c) 2026 Rekington. docs/rack_rigs.md
##
## A finished rig is one of the items of before (a money printer or a crypto miner of its size and coin); an unfinished one is a frame.
## Its parts are a holder of pc_catalog.gd: one, two or four boards, each with a processor, two memory sockets and one graphics card, a fan
## and a print unit for each board, and a link cable between each board and the next. Graphics cards make it a miner, print units a printer.

const KEY := "rp_rig"            # on the item row and on the rack's shelf: the id of its record (Inventory.INSTANCE_KEYS, mod.json)
const LINK := "hood_rp_rig_link"
const PRINT := "hood_rp_rig_print"
const PREFIX := "hood_rp_rig_"
const MINER := "hood_rp_miner_"
const PRINTER := "money_printer_"
const RAM_SOCKETS := 2
const FRAMES := {
	"small": {"id": "hood_rp_rig_small", "boards": 1, "name": "Rack Rig (Small)"},
	"medium": {"id": "hood_rp_rig_medium", "boards": 2, "name": "Rack Rig (Medium)"},
	"large": {"id": "hood_rp_rig_large", "boards": 4, "name": "Rack Rig (Large)"},
}
const FRAME_LINE := "An empty frame. Fill it with the Precision Computing Tools in the hand."
const NAMED := "Rack Rig, %s"

## ---------------------------------------------------------------- SUGGESTED numbers, for Rekington to confirm
## What a shop would ask for an empty frame. No NPC buys one: it may be full of parts, and who knows.
const FRAME_PRICE := {"small": 700, "medium": 750, "large": 800}
## What the age of a board is worth: the rig earns the average of its boards. 1989 to 1992 is what every machine of today has in it.
## PARTS_COUNT false: every rig earns exactly what the machine of its size and kind earned before, whatever is in it.
const PARTS_COUNT := false
const AGE_EARNS := {1: 1.0, 2: 1.2, 3: 1.5}
## Accepted 2026-12-21: in one home or shop the best 2 machines earn in full, the next 4 half, the rest a tenth.
const SHARES := [[2, 1.0], [4, 0.5]]
const REST := 0.1
## ----------------------------------------------------------------

var Catalog: GDScript


func _init() -> void:
	Catalog = load((get_script() as Script).resource_path.get_base_dir().path_join("pc_catalog.gd"))


## Always, also while the switch is off: a saved world keeps its frames.
static func register(hood, mod_id: String) -> void:
	for size: String in FRAMES:
		var id := StringName(String(FRAMES[size]["id"]))
		var base := StringName(PRINTER + size)
		if ItemDB.has_item(id) or not ItemDB.has_item(base):
			continue
		hood.items.derive(base, id, {"display_name": FRAMES[size]["name"], "description": FRAME_LINE, "illegal": false, "carry_only": true,
			"use_action": 0, "category": 1, "placeable_scene": null, "sell_value": 0, "buy_price": int(FRAME_PRICE[size]), "is_scrappable": false,
			"tint": Color(0.42, 0.44, 0.47)}, mod_id)


## Every finished machine reads "Rack Rig, <what it is>" while the switch is on. `was`: a dictionary the caller keeps.
static func set_names(on: bool, was: Dictionary) -> void:
	for key: Variant in ItemDB.items:
		var id := String(key)
		if not is_finished(id):
			continue
		var item := ItemDB.get_item(StringName(id))
		if item == null:
			continue
		if not was.has(id):
			was[id] = item.display_name
		item.display_name = NAMED % String(was[id]) if on else String(was[id])


static func is_frame(id: Variant) -> bool:
	return FRAMES.values().any(func(row: Dictionary) -> bool: return String(row["id"]) == String(id))


## A machine that can stand on a rack and earn.
static func is_finished(id: Variant) -> bool:
	var name := String(id)
	return FRAMES.has(name.trim_prefix(PRINTER)) and name.begins_with(PRINTER) or name.begins_with(MINER)


static func is_rig(id: Variant) -> bool:
	return is_frame(id) or is_finished(id)


static func size_of(id: Variant) -> String:
	var name := String(id)
	for start: String in [PREFIX, PRINTER, MINER]:
		if name.begins_with(start):
			var size := name.trim_prefix(start).get_slice("_", 0)
			return size if FRAMES.has(size) else ""
	return ""


## "miner", "printer", or "" for a frame.
static func kind_of_item(id: Variant) -> String:
	if not is_finished(id):
		return ""
	return "miner" if String(id).begins_with(MINER) else "printer"


## The empty holder of a rig of this size.
func shape(size: String) -> Dictionary:
	var count := int((FRAMES.get(size, FRAMES["small"]) as Dictionary)["boards"])
	var out: Dictionary = Catalog.holder(count, 0, count, 1)
	for board: Dictionary in out["boards"]:
		board["ram"] = Catalog._empty(RAM_SOCKETS)
		board["card"] = []
	out["link"] = Catalog._empty(count - 1)
	out["print"] = Catalog._empty(count)
	return out


## What a machine of today has in it: the cheapest parts it runs on.
func stock(size: String, kind: String) -> Dictionary:
	var out := shape(size)
	for b: int in (out["boards"] as Array).size():
		for row: Array in [["b%d.board", "hood_rp_board1"], ["b%d.cpu.0", "hood_rp_cpu1"], ["b%d.ram.0", "hood_rp_ram16"], ["fan.%d", "hood_rp_fan1"],
				["b%d.gpu.0", "hood_rp_gpu1"] if kind == "miner" else ["print.%d", PRINT]]:
			Catalog.put(out, String(row[0]) % b, Catalog.part(row[1]))
	for i: int in (out["link"] as Array).size():
		Catalog.put(out, "link.%d" % i, Catalog.part(LINK))
	return out


func _count(h: Dictionary, kind: String) -> int:
	return (Catalog.list(h) as Array).filter(func(one: Dictionary) -> bool: return Catalog.kind_of(one["id"]) == kind).size()


## What the parts in it make of it: "miner", "printer", or "" while there is neither a graphics card nor a print unit.
func kind_of(h: Dictionary) -> String:
	return "miner" if _count(h, "gpu") > 0 else ("printer" if _count(h, "print") > 0 else "")


## Why this part cannot go in there, "" when it can: the rules of every machine, and never both kinds.
func why_not_in(h: Dictionary, place: String, id: String) -> String:
	var why := String(Catalog.why_not_in(h, place, id))
	if why != "":
		return why
	if Catalog.kind_of(id) == "gpu" and _count(h, "print") > 0:
		return "Print units are in it. Not both"
	if Catalog.kind_of(id) == "print" and _count(h, "gpu") > 0:
		return "Graphics cards are in it. Not both"
	return ""


## A processor comes out only with its own fan off, on every board.
func why_not_out(h: Dictionary, place: String) -> String:
	var why := String(Catalog.why_not_out(h, place))
	if why == "" and Catalog.takes(place) == "cpu" and not (Catalog.at(h, "fan." + place.get_slice(".", 0).trim_prefix("b")) as Dictionary).is_empty():
		return "Take the fan off first"
	return why


## What it still lacks before it can be finished, "" when nothing.
func why_unfinished(h: Dictionary) -> String:
	var boards := (h["boards"] as Array).size()
	var kind := kind_of(h)
	var wants := [["b%d.board", "motherboard"], ["b%d.cpu.0", "processor"], ["fan.%d", "fan"]]
	if kind != "":
		wants.append(["b%d.gpu.0", "graphics card"] if kind == "miner" else ["print.%d", "print unit"])
	for b: int in boards:
		for row: Array in wants:
			if (Catalog.at(h, String(row[0]) % b) as Dictionary).is_empty():
				return "Board %d has no %s" % [b + 1, row[1]] if row[1] != "motherboard" else "Motherboard %d is missing" % (b + 1)
		if (h["boards"][b]["ram"] as Array).all(func(one: Dictionary) -> bool: return one.is_empty()):
			return "Board %d has no memory" % (b + 1)
	for i: int in (h["link"] as Array).size():
		if (h["link"][i] as Dictionary).is_empty():
			return "Boards %d and %d are not linked" % [i + 1, i + 2]
	return "No graphics cards or print units" if kind == "" else ""


## How many times what a machine of its size and kind earns. Worked out when it is finished and written down, never on a tick.
func factor(h: Dictionary, count := PARTS_COUNT) -> float:
	var boards: Array = h["boards"]
	if not count or boards.is_empty():
		return 1.0
	var sum := 0.0
	for board: Dictionary in boards:
		sum += float(AGE_EARNS.get(Catalog.age_of((board["board"] as Dictionary).get("id", "")), 1.0))
	return sum / float(boards.size())


## The share of the machine that is number `at` (0 is the best) of its home or shop.
static func share_at(at: int) -> float:
	var till := 0
	for row: Array in SHARES:
		till += int(row[0])
		if at < till:
			return float(row[1])
	return REST


## What every machine of one place earns of its own output. rows: [{key, dollars}], dollars an hour by itself. -> {key: [share, how many better]}
static func shares(rows: Array) -> Dictionary:
	var order := rows.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["dollars"]), float(b["dollars"])):
			return float(a["dollars"]) > float(b["dollars"])
		return String(a["key"]).naturalnocasecmp_to(String(b["key"])) < 0)   # equals keep their order whoever asks
	var out := {}
	for i: int in order.size():
		out[order[i]["key"]] = [share_at(i), i]
	return out


## Why a machine earns less, for its screen and the computer. "" for one that earns in full.
static func share_line(share: float, better: int) -> String:
	if share >= 1.0:
		return ""
	return "%s, %d earn more here" % ["Half" if is_equal_approx(share, 0.5) else ("A tenth" if is_equal_approx(share, 0.1) else "%d%%" % roundi(share * 100.0)), better]
