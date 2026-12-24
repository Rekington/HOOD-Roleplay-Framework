extends RefCounted
## The parts of a computer and the two tool kits: items, values, what fits where, and the one format in which a machine
## holds its parts. Keep the two copies of this file equal: hood_rp/pc_catalog.gd and hood_rp_server/data/pc_catalog.gd.
## Pure: nothing here knows of a computer, a player or the store, so a rack can use it as it is. MIT License, Copyright
## (c) 2026 Rekington. docs/computer_parts.md
##
##   part   = {"id", "sn", "x"?}            {} is an empty socket
##   board  = {"board": part, "cpu": [part], "ram": [part x4], "gpu": [part], "card": [part]}   a computer has room for CARDS cards, a board in a rack for one
##   holder = {"boards": [board], "bay": [part], "fan": [part]}, a Rack Rig also "link": [part], "print": [part]
## A socket's name: "b0.board", "b0.cpu.0", "b0.ram.2", "b0.gpu.0", "b0.card.0", "bay.1", "fan.0".

const PART_KEY := "rp_part"     # the serial on an item row (Inventory.INSTANCE_KEYS, mod.json)
const BASE := &"circuit_board"
const AGES := {1: "1989 to 1992", 2: "1993 to 1996", 3: "1997 to 2000"}
const KINDS := {"board": "Motherboard", "cpu": "Processor", "ram": "Memory", "gpu": "Graphics card", "drive": "Hard drive", "fan": "Fan", "card": "Expansion card", "link": "Link cable", "print": "Print unit"}
const LEAST_RAM := 32
const RAM_SOCKETS := 4
const BAYS := 3
const CARDS := 3                # in a computer: a Watchdog Card, a Server Card and a Tunnel Card at once
const SERVER_CARD := "hood_rp_server_card"
const TUNNEL_CARD := "hood_rp_tunnel"   # its item is computer_item.gd's
const NET_CARDS := [SERVER_CARD, TUNNEL_CARD]   # only go in while the server has `net_cards` on

## SUGGESTED values, for Rekington to confirm. What an NPC pays; a shop asks twice as much. The stock parts (STOCK) add up to what a
## new computer sells for today: 450, in the shop $900.
const VALUE := {
	"hood_rp_board1": 60, "hood_rp_board2": 110, "hood_rp_board3": 220,
	"hood_rp_cpu1": 60, "hood_rp_cpu2": 125, "hood_rp_cpu3": 260,
	"hood_rp_ram16": 15, "hood_rp_ram32": 35, "hood_rp_ram128": 70,
	"hood_rp_drive320": 50, "hood_rp_drive512": 70, "hood_rp_drive2g": 120,
	"hood_rp_gpu1": 40, "hood_rp_gpu2": 85, "hood_rp_gpu3": 190,
	"hood_rp_fan1": 5, "hood_rp_fan2": 10, "hood_rp_fan3": 20,
	"hood_rp_tools_pc": 30, "hood_rp_tools_net": 45, "hood_rp_server_card": 120,
	"hood_rp_rig_link": 6, "hood_rp_rig_print": 20,
}
## What a shop asks for a computer, the same as today. While `pc_cases` is on no NPC buys one: whoever wants the money takes it apart.
const COMPUTERS := {"hood_rp_pc_hearth": 900, "hood_rp_pc_pressroom": 1000, "hood_rp_pc_nodeos": 1200}
## In the hardware store. Everything of 1997 to 2000 comes from a bench or out of a machine.
const SOLD := ["hood_rp_tools_pc", "hood_rp_tools_net", "hood_rp_board1", "hood_rp_board2", "hood_rp_cpu1", "hood_rp_cpu2", "hood_rp_ram16", "hood_rp_ram32",
	"hood_rp_drive320", "hood_rp_drive512", "hood_rp_gpu1", "hood_rp_gpu2", "hood_rp_fan1", "hood_rp_fan2"]
const STOCK := {"b0.board": "hood_rp_board2", "b0.cpu.0": "hood_rp_cpu2", "b0.ram.0": "hood_rp_ram32", "b0.ram.1": "hood_rp_ram32",
	"b0.gpu.0": "hood_rp_gpu2", "bay.0": "hood_rp_drive320", "fan.0": "hood_rp_fan2"}

## kind, age (0: fits every board), ram, disk and docs in MB, watts.
const PARTS := {
	"hood_rp_board1": {"kind": "board", "age": 1, "watts": 12}, "hood_rp_board2": {"kind": "board", "age": 2, "watts": 16}, "hood_rp_board3": {"kind": "board", "age": 3, "watts": 22},
	"hood_rp_cpu1": {"kind": "cpu", "age": 1, "watts": 8}, "hood_rp_cpu2": {"kind": "cpu", "age": 2, "watts": 18}, "hood_rp_cpu3": {"kind": "cpu", "age": 3, "watts": 34},
	"hood_rp_ram16": {"kind": "ram", "age": 1, "ram": 16, "watts": 2}, "hood_rp_ram32": {"kind": "ram", "age": 2, "ram": 32, "watts": 2}, "hood_rp_ram128": {"kind": "ram", "age": 3, "ram": 128, "watts": 4},
	"hood_rp_gpu1": {"kind": "gpu", "age": 1, "watts": 6}, "hood_rp_gpu2": {"kind": "gpu", "age": 2, "watts": 12}, "hood_rp_gpu3": {"kind": "gpu", "age": 3, "watts": 30},
	"hood_rp_drive320": {"kind": "drive", "age": 1, "disk": 320, "docs": 64, "watts": 10}, "hood_rp_drive512": {"kind": "drive", "age": 2, "disk": 512, "docs": 64, "watts": 10},
	"hood_rp_drive2g": {"kind": "drive", "age": 3, "disk": 2048, "docs": 256, "watts": 12},
	"hood_rp_fan1": {"kind": "fan", "age": 1, "watts": 2}, "hood_rp_fan2": {"kind": "fan", "age": 2, "watts": 3}, "hood_rp_fan3": {"kind": "fan", "age": 3, "watts": 4},
	"hood_rp_watchdog": {"kind": "card", "age": 0, "watts": 3}, "hood_rp_wifi": {"kind": "card", "age": 0, "watts": 3}, "hood_rp_server_card": {"kind": "card", "age": 0, "watts": 6}, "hood_rp_tunnel": {"kind": "card", "age": 0, "watts": 3},
	"hood_rp_rig_link": {"kind": "link", "age": 0, "watts": 0}, "hood_rp_rig_print": {"kind": "print", "age": 0, "watts": 20},   # a Rack Rig's, data/rig_rules.gd
}
## Our new items; the memory, drives and the Watchdog Card of before are net_item.gd's. Names are invented.
const ITEMS := {
	"hood_rp_board1": ["Brick Motherboard", "For parts of 1989 to 1992. Long black slots, sockets for short memory.", Color(0.32, 0.42, 0.2)],
	"hood_rp_board2": ["Harbour Motherboard", "For parts of 1993 to 1996. Short white slots.", Color(0.16, 0.4, 0.26)],
	"hood_rp_board3": ["Skyline Motherboard", "For parts of 1997 to 2000. A slot of its own for the graphics card.", Color(0.14, 0.24, 0.42)],
	"hood_rp_cpu1": ["Brick 33 Processor", "1989 to 1992. A grey square with a hundred legs.", Color(0.4, 0.4, 0.43)],
	"hood_rp_cpu2": ["Harbour 90 Processor", "1993 to 1996. Gold on top, do not touch the pins.", Color(0.5, 0.42, 0.3)],
	"hood_rp_cpu3": ["Skyline 450 Processor", "1997 to 2000. A black cartridge that stands on its edge.", Color(0.12, 0.12, 0.14)],
	"hood_rp_ram16": ["RAM Stick 16 MB", "1989 to 1992. Short memory for an old board.", Color(0.4, 0.45, 0.2)],
	"hood_rp_drive320": ["Hard Drive 320 MB", "What every new computer comes with. Room for programs and documents.", Color(0.5, 0.52, 0.55)],
	"hood_rp_gpu1": ["Marlin 256 Graphics Card", "1989 to 1992. 256 colours on a long card.", Color(0.36, 0.4, 0.2)],
	"hood_rp_gpu2": ["Marlin 64 Graphics Card", "1993 to 1996. Smooth windows.", Color(0.18, 0.42, 0.28)],
	"hood_rp_gpu3": ["Marlin Rapid Graphics Card", "1997 to 2000. With a small fan of its own.", Color(0.16, 0.26, 0.5)],
	"hood_rp_fan1": ["Fan 40 mm", "Sits on a processor. Loud.", Color(0.2, 0.2, 0.22)],
	"hood_rp_fan2": ["Fan 60 mm", "Sits on a processor.", Color(0.16, 0.16, 0.18)],
	"hood_rp_fan3": ["Fan 80 mm", "Sits on a processor. You hardly hear it.", Color(0.12, 0.12, 0.14)],
	"hood_rp_server_card": ["Server Card", "Goes in a computer. Server Manager needs it.", Color(0.24, 0.3, 0.44)],
	"hood_rp_tools_pc": ["Precision Computing Tools", "Small screwdrivers and tweezers in a roll. Opens a computer.", Color(0.5, 0.2, 0.16)],
	"hood_rp_tools_net": ["Networking and Diagnostic Tools", "Crimper, stripper and a cable tester. Finds out why a computer is dead.", Color(0.18, 0.28, 0.46)],
	"hood_rp_rig_link": ["Board Link Cable", "Joins two motherboards of a Rack Rig.", Color(0.62, 0.6, 0.55)],
	"hood_rp_rig_print": ["Print Unit", "1989 to 2000. Plates, rollers and wet ink. Makes a Rack Rig print money.", Color(0.24, 0.36, 0.28)],
}
## Install disks (feature `program_disks`): one item for each program, so a stack is always one program. [name, line, colour, the program
## in modules/hoodnet.gd WARES, its price there]. The program's price is the disk's; what an NPC pays for one is SUGGESTED, a quarter.
const DISKS := {
	"hood_rp_disk_pressroom": ["PressRoom Install Disk", "Print Queue, Rig Setup and Output Log. Put it in at a computer, no line needed.", Color(0.16, 0.16, 0.19), "pressroom", 600],
	"hood_rp_disk_servers": ["Server Manager Install Disk", "Files, printing and backups. Put it in at a computer, no line needed.", Color(0.2, 0.27, 0.42), "servers", 300],
	"hood_rp_disk_ledger": ["Ledgerline Install Disk", "Run your shops from a computer. Put it in there, no line needed.", Color(0.72, 0.68, 0.56), "ledger", 500],
}
const DISK_STACK := 5
const TOOLS_PC := "hood_rp_tools_pc"
const TOOLS_NET := "hood_rp_tools_net"

static var _net_cards := false


## Both sides say here whether `net_cards` is on: without it no Server Card and no Tunnel Card goes in like a part. What is in, stays in.
static func set_net_cards(on: bool) -> void:
	_net_cards = on


## Always, also while the switches are off: saved pockets keep their parts.
static func register(hood, mod_id: String) -> void:
	if not ItemDB.has_item(BASE):
		return
	for id: String in ITEMS:
		if ItemDB.has_item(StringName(id)):
			continue
		var kit: bool = id == TOOLS_PC or id == TOOLS_NET
		hood.items.derive(BASE, StringName(id), {"display_name": ITEMS[id][0], "description": ITEMS[id][1], "category": 3,
			"max_stack": 1 if kit else 4, "sell_value": int(VALUE[id]), "buy_price": int(VALUE[id]) * 2, "illegal": id == "hood_rp_rig_print", "is_scrappable": false,
			"unlock_tier": 0, "icon": null, "icon_shape": 8, "tint": ITEMS[id][2]}, mod_id)
	for id: String in DISKS:
		if ItemDB.has_item(StringName(id)):
			continue
		hood.items.derive(BASE, StringName(id), {"display_name": DISKS[id][0], "description": DISKS[id][1], "category": 3,
			"max_stack": DISK_STACK, "sell_value": int(DISKS[id][4]) / 4, "buy_price": int(DISKS[id][4]), "illegal": false, "is_scrappable": false,
			"unlock_tier": 0, "icon": null, "icon_shape": 8, "tint": DISKS[id][2]}, mod_id)


## The values of the block above on every part (`parts`), and the price of the computers (`cases`), or everything as it was.
## No NPC buys a computer that has a record: it may be empty, and who knows. `was`: a dictionary the caller keeps, filled the first time.
static func set_prices(cases: bool, parts: bool, was: Dictionary) -> void:
	for id: String in VALUE.keys() + COMPUTERS.keys():
		if not ItemDB.has_item(StringName(id)):
			continue
		var item := ItemDB.get_item(StringName(id))
		if not was.has(id):
			was[id] = [item.sell_value, item.buy_price]
		item.sell_value = int(was[id][0])
		item.buy_price = int(was[id][1])
		if cases and COMPUTERS.has(id):
			item.sell_value = 0
			item.buy_price = int(COMPUTERS[id])
		elif parts and VALUE.has(id):
			item.sell_value = int(VALUE[id])
			item.buy_price = int(VALUE[id]) * 2


## The install disk of a program, "" when it has none.
static func disk_of(program: String) -> String:
	for id: String in DISKS:
		if DISKS[id][3] == program:
			return id
	return ""


static func kind_of(id: Variant) -> String:
	return String((PARTS.get(String(id), {}) as Dictionary).get("kind", ""))


static func age_of(id: Variant) -> int:
	return int((PARTS.get(String(id), {}) as Dictionary).get("age", 0))


## The line under a part in the inventory: "Memory, 1993 to 1996, 32 MB".
static func fact(id: String) -> String:
	if id == TOOLS_PC:
		return "In the hand at a computer: open the case"
	if id == TOOLS_NET:
		return "In the hand at a computer: test it"
	var row: Dictionary = PARTS.get(id, {})
	if row.is_empty():
		return ""
	var out := String(KINDS[row["kind"]])
	if AGES.has(int(row["age"])):
		out += ", " + String(AGES[int(row["age"])])
	for key: String in ["ram", "disk"]:
		if row.has(key):
			out += ", %d MB" % int(row[key])
	return out


# ------------------------------------------------------------------ the holder

static func new_serial() -> String:
	return Crypto.new().generate_random_bytes(4).hex_encode()


static func part(id: String, serial := "", more := {}) -> Dictionary:
	var out := {"id": id, "sn": serial if serial != "" else new_serial()}
	if not more.is_empty():
		out["x"] = more
	return out


static func _empty(count: int) -> Array:
	var out: Array = []
	for i: int in count:
		out.append({})
	return out


static func board(gpus := 1, cards := 1) -> Dictionary:
	return {"board": {}, "cpu": _empty(1), "ram": _empty(RAM_SOCKETS), "gpu": _empty(gpus), "card": _empty(cards)}


## Without numbers: a computer. A machine with its own numbers (a rack) has one card on a board.
static func holder(boards := 0, bays := BAYS, fans := 1, gpus := 1) -> Dictionary:
	var out := {"boards": [], "bay": _empty(bays), "fan": _empty(fans)}
	for i: int in maxi(boards, 1):
		(out["boards"] as Array).append(board(gpus, CARDS if boards == 0 else 1))
	return out


## Every socket by name, in the order they are worked on.
static func sockets(h: Dictionary) -> Array:
	var out: Array = []
	for b: int in (h["boards"] as Array).size():
		out.append("b%d.board" % b)
		for kind: String in ["cpu", "ram", "gpu", "card"]:
			for i: int in (h["boards"][b][kind] as Array).size():
				out.append("b%d.%s.%d" % [b, kind, i])
	for kind: String in ["bay", "fan", "link", "print"]:
		for i: int in (h.get(kind, []) as Array).size():
			out.append("%s.%d" % [kind, i])
	return out


static func has_socket(h: Dictionary, place: String) -> bool:
	return sockets(h).has(place)


## The part in a socket, {} for an empty one. The socket must exist.
static func at(h: Dictionary, place: String) -> Dictionary:
	var bits := place.split(".")
	if bits.size() == 3:
		return h["boards"][int(bits[0].trim_prefix("b"))][bits[1]][int(bits[2])]
	return h["boards"][int(bits[0].trim_prefix("b"))]["board"] if bits[1] == "board" else h[bits[0]][int(bits[1])]


static func put(h: Dictionary, place: String, what: Dictionary) -> void:
	var bits := place.split(".")
	if bits.size() == 3:
		h["boards"][int(bits[0].trim_prefix("b"))][bits[1]][int(bits[2])] = what
	elif bits[1] == "board":
		h["boards"][int(bits[0].trim_prefix("b"))]["board"] = what
	else:
		h[bits[0]][int(bits[1])] = what


## The socket this part is in, "" for none.
static func find(h: Dictionary, id: String) -> String:
	for place: String in sockets(h):
		if String((at(h, place) as Dictionary).get("id", "")) == id:
			return place
	return ""


## The kind of part a socket takes.
static func takes(place: String) -> String:
	var bits := place.split(".")
	var kind := String(bits[1] if bits.size() == 3 or bits[1] == "board" else bits[0])
	return "drive" if kind == "bay" else kind


static func list(h: Dictionary) -> Array:
	return sockets(h).map(func(place: String) -> Dictionary: return at(h, place)).filter(func(one: Dictionary) -> bool: return not one.is_empty())


## What a save says, made whole again: the shape of `like`, only parts we know, each of the kind its socket takes. A serial that is there
## twice is there once. Age is not asked: what is in, is in.
static func clean(saved: Variant, like: Dictionary) -> Dictionary:
	var out := like.duplicate(true)
	if not saved is Dictionary:
		return out
	var seen := {}
	for place: String in sockets(out):
		var got := _dig(saved, place)
		var id := str(got.get("id", ""))
		var sn := str(got.get("sn", ""))
		if kind_of(id) != takes(place) or sn == "" or seen.has(sn):
			continue
		seen[sn] = true
		put(out, place, part(id, sn, got["x"] if got.get("x") is Dictionary else {}))
	return out


static func _dig(saved: Dictionary, place: String) -> Dictionary:
	var here: Variant = saved
	for bit: String in place.split("."):
		if bit.begins_with("b") and bit.trim_prefix("b").is_valid_int():
			here = (here as Dictionary).get("boards") if here is Dictionary else null
			bit = bit.trim_prefix("b")
		if here is Array and bit.is_valid_int() and int(bit) < (here as Array).size():
			here = here[int(bit)]
		elif here is Dictionary:
			here = (here as Dictionary).get(bit)
		else:
			return {}
	return here if here is Dictionary else {}


## A new computer.
static func stock() -> Dictionary:
	var out := holder()
	for place: String in STOCK:
		put(out, place, part(STOCK[place]))
	return out


## The computer of before the parts were items: {ram: [4 ids], bay: [2], slot: [up to CARDS]}. What it had stays in it, and it gets the stock parts
## that nobody spoke of then.
static func from_old(parts: Dictionary) -> Dictionary:
	var out := stock()
	for i: int in RAM_SOCKETS:
		var id := str((parts["ram"] as Array)[i])
		put(out, "b0.ram.%d" % i, part(id) if kind_of(id) == "ram" else {})
	for i: int in 2:
		var id := str((parts["bay"] as Array)[i])
		put(out, "bay.%d" % (i + 1), part(id) if kind_of(id) == "drive" else {})
	for i: int in mini((parts["slot"] as Array).size(), CARDS):
		var card := str((parts["slot"] as Array)[i])
		put(out, "b0.card.%d" % i, part(card) if kind_of(card) == "card" else {})
	return out


## Why this part cannot go in there, "" when it can.
static func why_not_in(h: Dictionary, place: String, id: String) -> String:
	if not has_socket(h, place):
		return "There is no such socket"
	if not at(h, place).is_empty():
		return "Something is in there already"
	if kind_of(id) == "" or kind_of(id) != takes(place):
		return "That does not go in there"
	if NET_CARDS.has(id):
		if not _net_cards:
			return "Nothing here uses that card yet"
		if find(h, id) != "":
			return "There is one in it already"
	if not place.begins_with("b") or place.begins_with("bay") or takes(place) == "board":
		return ""
	var under := at(h, place.get_slice(".", 0) + ".board")
	if under.is_empty():
		return "The motherboard goes in first"
	if age_of(id) != 0 and age_of(id) != age_of(under["id"]):
		return "Wrong age. This board takes %s" % String(AGES.get(age_of(under["id"]), "other parts"))
	return ""


static func why_not_out(h: Dictionary, place: String) -> String:
	if not has_socket(h, place):
		return "There is no such socket"
	if at(h, place).is_empty():
		return "There is nothing in there"
	if place.ends_with(".board"):
		var b: Dictionary = h["boards"][int(place.trim_prefix("b").get_slice(".", 0))]
		for kind: String in ["cpu", "ram", "gpu", "card"]:
			if (b[kind] as Array).any(func(one: Dictionary) -> bool: return not one.is_empty()):
				return "Take everything off the motherboard first"
	if takes(place) == "cpu" and (h["boards"] as Array).size() == 1 and (h["fan"] as Array).any(func(one: Dictionary) -> bool: return not one.is_empty()):
		return "Take the fan off first"
	return ""


## {ram, disk, docs} in MB.
static func totals(h: Dictionary) -> Dictionary:
	var out := {"ram": 0, "disk": 0, "docs": 0}
	for one: Dictionary in list(h):
		for key: String in out:
			out[key] = int(out[key]) + int((PARTS[one["id"]] as Dictionary).get(key, 0))
	return out


static func watts(h: Dictionary) -> int:
	return list(h).reduce(func(sum: int, one: Dictionary) -> int: return sum + int(PARTS[one["id"]].get("watts", 0)), 0)


static func value(h: Dictionary) -> int:
	return list(h).reduce(func(sum: int, one: Dictionary) -> int: return sum + int(VALUE.get(one["id"], 0)), 0)


## What it lacks to start, "" when it starts.
static func why_dead(h: Dictionary) -> String:
	var had := {}
	for one: Dictionary in list(h):
		had[kind_of(one["id"])] = true
	for row: Array in [["board", "No motherboard in it"], ["cpu", "No processor in it"], ["fan", "No fan on the processor"], ["ram", "No memory in it"],
			["gpu", "No graphics card in it"], ["drive", "No hard drive in it"]]:
		if not had.has(row[0]):
			return row[1]
	return "" if int(totals(h)["ram"]) >= LEAST_RAM else "Not enough memory in it"
