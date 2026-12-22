extends RefCounted
## HOOD 2000: what this computer is made of, as data: every part in the case and what is built in, for Device Manager
## (device_manager.gd) and for the start screen (os_boot.gd). Pure but for the names of items. It only knows what the
## server sent: `hw.parts` (modules/pc_parts.gd) for whoever is logged on, `bios.parts` (modules/pc_power.gd) while it
## starts. A kind of part it does not know is shown by the name of its item. MIT License, Copyright (c) 2026 Rekington.

## category -> [title, icon], in the order of the tree.
const GROUPS := {"processor": ["Processors", "cp_hardware"], "memory": ["Memory", "hw_ram"], "disk": ["Disk drives", "hw_drive"],
	"display": ["Display adapters", "hw_card"], "monitor": ["Monitors", "cp_display"], "network": ["Network adapters", "net"],
	"card": ["Expansion cards", "hw_card"], "keyboard": ["Keyboards", "cp_keyboard"], "mouse": ["Mice", "cp_mouse"],
	"system": ["System devices", "my_computer"]}
## A kind of socket, as the server calls it -> [category, what the socket is called].
const KINDS := {"ram": ["memory", "Memory socket"], "bay": ["disk", "Drive bay"], "slot": ["card", "Slot"], "cpu": ["processor", "Processor socket"],
	"board": ["system", "Case"], "gpu": ["display", "Graphics slot"], "fan": ["system", "Fan mount"], "drive": ["disk", "Drive bay"], "net": ["network", "Network slot"]}
const OLD := {"ram": ["hood_rp_ram32", "hood_rp_ram32"]}   # a computer whose case the server says nothing of
const CPU := "HOOD-586 at 233 MHz"
const FINE := "This device is working properly."


static func _parts(state: Dictionary) -> Dictionary:
	for key: String in ["hw", "bios"]:
		var from: Variant = state.get(key)
		if from is Dictionary and from.get("parts") is Dictionary:
			return from["parts"]
	return OLD


## A socket holds the id of an item, or a row with one.
static func _id_of(held: Variant) -> String:
	return str(held.get("id", "")) if held is Dictionary else (str(held) if held != null else "")


## [name, what it does] of a part. `Case`: hardware.gd, which knows the first ones.
static func _named(id: String, Case: GDScript) -> Array:
	if Case.PARTS.has(id):
		return [String(Case.PARTS[id][0]), String(Case.PARTS[id][2])]
	if not ItemDB.has_item(StringName(id)):
		return ["Unknown device", ""]
	var item := ItemDB.get_item(StringName(id))
	return [item.display_name, item.description]


## Every device of this machine: [{group, id, name, where, says, status, ok}]. `Case`: hardware.gd. `disk`: MB of the
## disk it was bought with.
static func list(state: Dictionary, Case: GDScript, disk: int) -> Array:
	var out: Array = []
	var has := {}
	var parts := _parts(state)
	for kind: Variant in parts:
		var row: Array = KINDS.get(kind, ["system", str(kind).capitalize()])
		var sockets: Array = parts[kind] if parts[kind] is Array else [parts[kind]]
		for i: int in sockets.size():
			var id := _id_of(sockets[i])
			if id == "":
				continue
			var called := _named(id, Case)
			has[row[0]] = true
			has[kind] = true
			out.append(_row(row[0], "%s%d" % [kind, i], called[0], "%s %d" % [row[1], i + 2 if kind == "slot" and i > 0 else i + 1] if sockets.size() > 1 or kind == "slot" else row[1], called[1]))
	if not has.has("processor"):
		out.append(_row("processor", "cpu", CPU, "On the system board", "Does the work."))
	if not parts.has("drive"):   # else every drive is a part of its own
		out.append(_row("disk", "disk", "HOOD-DISK %d MB" % disk, "Built in", "Programs on C:, your documents on D:."))
	if not has.has("display"):
		out.append(_row("display", "gpu", "HOOD Graphics", "On the system board", "Draws the desktop."))
	out.append(_row("monitor", "monitor", "Colour monitor", "Monitor socket", "What you look at."))
	out.append(_row("keyboard", "keyboard", "Standard keyboard", "Keyboard socket", "Your own keys work on it."))
	out.append(_row("mouse", "mouse", "Two button mouse", "Mouse socket", "Point and click."))
	if not has.has("board"):
		out.append(_row("system", "board", "System board", "Case", "Everything is plugged into it."))
	out.append(_row("system", "power", "Power supply, 250 W", "Case", "Feeds every part."))
	out.append(_row("system", "speaker", "System speaker", "Case", "Beeps."))
	_network(state, out)
	return out


static func _network(state: Dictionary, out: Array) -> void:
	var net: Variant = state.get("net")
	if net is Dictionary:
		var card := _row("network", "net", "HOOD Ethernet", "Network slot", "One port for a Network Cable.")
		if not bool(net.get("online", false)):
			card["status"] = "%s\nIt is not online: %s" % [FINE, str(net.get("text", "")) if str(net.get("text", "")) != "" else "no connection."]
		out.append(card)
	elif state.get("bios") is Dictionary and bool(state["bios"].get("net", false)):
		out.append(_row("network", "net", "HOOD Ethernet", "Network slot", ""))
	var line: Variant = state.get("line")
	if line is Dictionary and bool(line.get("modem", false)):
		out.append(_row("network", "modem", "HOOD Modem", "On the system board", "Dials HOOD.Net over the phone line."))
	var link: Variant = state.get("kst")
	if link is Dictionary and bool(link.get("card", false)):
		out.append(_row("card", "second", "Tunnel Card", "Slot 2", "The Network Setup Wizard works on it."))
	elif state.has("slot2"):
		var odd := _row("card", "second", "Unknown device", "Slot 2", "")
		odd["ok"] = false
		odd["status"] = "No driver for this device is installed."
		out.append(odd)


static func _row(group: String, id: String, called: String, where: String, says: String) -> Dictionary:
	return {"group": group, "id": id, "name": called, "where": where, "says": says, "status": FINE, "ok": true}


## The start screen's lines, one after the other: [text, seconds until the next one]. "%d" in a line counts up to `ram`.
static func start_lines(state: Dictionary, Case: GDScript, disk: int, ram: int, system: String) -> Array:
	var all := list(state, Case, disk)
	var out: Array = [["HOOD BIOS 2.00", 1.0], ["", 0.0], ["Processor ..... " + ", ".join(_names(all, "processor")), 1.0],
		["Memory test ..... %d KB", 5.0]]
	for row: Dictionary in all:
		if row["group"] == "memory":
			out.append(["  %s ..... %s" % [row["where"], row["name"]], 0.6])
	for row: Array in [["disk", "Disk"], ["display", "Graphics"], ["card", "Card"], ["monitor", "Monitor"], ["keyboard", "Keyboard"], ["mouse", "Mouse"], ["network", "Network"]]:
		for called: String in _names(all, row[0]):
			out.append(["%s ..... %s" % [row[1], called], 0.8])
	for row: Dictionary in all:
		if row["group"] == "system" and not row["id"] in ["board", "power", "speaker"]:
			out.append(["%s ..... %s" % [row["where"], row["name"]], 0.8])
	out.append_array([["", 0.0], ["Starting %s" % system, 1.5]])
	return out


static func _names(all: Array, group: String) -> Array:
	return all.filter(func(row: Dictionary) -> bool: return row["group"] == group).map(func(row: Dictionary) -> String: return row["name"])
