extends MarginContainer
## HOOD 2000: the Network Setup Wizard: joins this computer to the owner's gang, or its Shared folder to another computer of
## theirs in the same home, and ends that again. The server (modules/gang_terminal.gd) looks at everything once more. MIT
## License, Copyright (c) 2026 Rekington. Design 17.1.
##
## Its first page for a basic network ("basic"; args {basic: true}, opened by itself on the Network Map of a place with no box yet): what
## this kind of building needs, with a tick at what is there, and the button to the Network Upgrade Wizard. It reads `net_view`
## (docs/home_network.md) and changes nothing: boxes are bought, powered and plugged in the world.

const SHARES := [["output", "What the machines make, as one sum"], ["storage", "What lies in the storage, at this computer"], ["production", "Every machine, at this computer"]]

var _os
var _w
var _got := {}
var _what := ""               # "gang", or the id of another computer
var _name := ""
var _shares := {}
var _step := ""
var _was := ""                # what the page of the second slot shows
var _then := 0.0              # seconds the bar still runs
var _view := {}               # the last net_view, for the basic page
var _basic := ""              # what that page was made from


func setup(os, _id: String, args := {}) -> void:
	_os = os
	_w = os._part("os_wizard.gd")
	_w.name = "Wizard"
	add_child(_w)
	_w.begin(os, "network_wizard", _close)
	_view = os.net_view
	if _nets() and (bool(args.get("basic", false)) or not _joins()):
		_needs()
	else:
		_welcome()
	if _joins():
		os.ask.call_deferred("link_find")
	if _nets():
		os.ask.call_deferred("net_view")


func open_args(args: Dictionary) -> void:
	if bool(args.get("basic", false)) and _nets() and _then <= 0.0:
		_needs()


## Does this computer know a network of cables, and may it join a gang or another computer?
func _nets() -> bool:
	return _os.state.has("net")


func _joins() -> bool:
	return _os.state.has("links")


func _close() -> void:
	_os.close_window(_os.window_of(self).id, true)


func fill_toolbar(_box: HBoxContainer) -> void:
	pass


func refresh(_state: Dictionary) -> void:
	if (_step == "fitting" and bool(_card().get("card", false))) or (_step == "taking" and not bool(_card().get("card", false))):
		_then = 0.0
		_slot()
	elif (_step == "slot" or _step == "switching") and _was != str([_card().get("card"), _card().get("on"), _card().get("shut")]):
		_slot()


## The second slot of this computer (hood_rp_server modules/kastel_link.gd). {} for who may not know of it.
func _card() -> Dictionary:
	return _os.state["kst"] if _os.state.get("kst") is Dictionary else {}


func status_text() -> String:
	return ""


func data_seen(d: Dictionary) -> void:
	if str(d.get("kind", "")) == "links":
		_got = d
		if _step == "what":
			_pick()


func net_seen(view: Dictionary) -> void:
	_view = view
	if _step == "basic" and _basic != str(needs(_view)):
		_needs()


func _gang() -> Dictionary:
	return _got.get("gang", {}) if _got.get("gang") is Dictionary else {}


func _pals() -> Array:
	return _got.get("pals", []) if _got.get("pals") is Array else []


func _pal() -> Dictionary:
	for p: Dictionary in _pals():
		if str(p.get("at", "")) == _what:
			return p
	return {}


func _welcome() -> void:
	_step = "welcome"
	_w.show_page("Network Setup Wizard", [_w.words(("It says what the network here needs. It also joins" if _nets() else "It joins") + " this computer to others: to your gang, or to another computer of yours in this home."),
		_w.words("Printers and miners need no wizard. They join by a cable: look at the Network Map.")], Callable(), _pick)


func _pick() -> void:
	_step = "what"
	var gang := _gang()
	var title := "My gang"
	if str(gang.get("name", "")) != "":
		title = "My gang: %s%s" % [str(gang["name"]), ", joined" if bool(gang.get("on", false)) else ""]
	var rows: Array = [["gang", title, str(gang.get("why", "")) if not _got.is_empty() else "Asking"]]
	if _nets():
		rows.push_front(["basic", "This network: what it needs"])
	for p: Dictionary in _pals():
		rows.append([str(p.get("at", "")), "Mine: %s%s" % [str(p.get("name", "")), ", joined" if bool(p.get("on", false)) else ""]])
	if _pals().is_empty():
		rows.append(["none", "Another computer of mine", "You have no other one set up in this home"])
	if not _card().is_empty():
		var card := _card()
		if bool(card["card"]):
			rows.append(["card", "The KASTEL network: %s" % ("up" if bool(card["on"]) else "down")])
		else:
			rows.append(["card", "The second slot", "" if bool(card["has"]) else "You have no Tunnel Card on you"])
	if _os.can_open("network_upgrade"):
		rows.append(["upgrade", "This network: what it needs to carry more"])
	rows.append(["machines", "Printers and miners", "They join by a cable. See the Network Map"])
	if not rows.any(func(row: Array) -> bool: return row[0] == _what and (row.size() < 3 or row[2] == "")):
		_what = ""
	_w.show_page("What do you want to connect?", [_os.radios(rows, _what, func(id: String) -> void:
		_what = id
		_w.next_button().disabled = false)], _welcome, func() -> void:
		if _what == "card":
			_slot()
		elif _what == "basic":
			_needs()
		elif _what == "upgrade":
			_os.open_program.call_deferred("network_upgrade")
			_close()
		else:
			_bar("Looking", 1.5, "look"))
	_w.next_button().disabled = _what == ""


# ------------------------------------------------------------------ a basic network

## What this kind of building needs: [{id, item, ok, text, fix}], from a net_view. Pure.
static func needs(view: Dictionary) -> Array:
	var shop := str(view.get("pid", "")).begins_with("shop:")
	var here := str(view.get("here", ""))
	var of := {}               # kind -> its rows
	var first := ""            # the box on the internet slot
	for row: Variant in (view["nodes"] if view.get("nodes") is Array else []):
		if row is Dictionary:
			(of.get_or_add(str(row.get("kind", "")), []) as Array).append(row)
	for edge: Variant in (view["edges"] if view.get("edges") is Array else []):
		if edge is Array and (edge as Array).size() >= 4:
			for way: Array in [[0, 2], [2, 0]]:
				if str(edge[way[0]]).begins_with("line:"):
					first = str(edge[way[1]])
	var wired := func(row: Dictionary) -> bool: return ["online", "network"].has(str(row.get("state", "")))
	var dark := func(row: Dictionary) -> bool: return str(row.get("state", "")) == "dark"
	var out: Array = []
	var add := func(id: String, item: String, ok: bool, text: String, fix: String) -> void:
		out.append({"id": id, "item": item, "ok": ok, "text": text, "fix": "" if ok else fix})
	var box := "Router" if shop else "Home Hub"
	var boxes: Array = of.get("router" if shop else "hub", [])
	var on_slot: Array = boxes.filter(func(row: Dictionary) -> bool: return str(row.get("nid", "")) == first)
	var box_fix := "Put one down, run a power wire to its back, and a Network Cable from the internet slot into its line port."
	if not on_slot.is_empty():
		box_fix = "It has no power. Run a power wire to its back."
	elif not boxes.is_empty():
		box_fix = "It is here. Run a Network Cable from the internet slot into its line port."
	add.call("box", "hood_rp_net_router" if shop else "hood_rp_net_hub", on_slot.any(func(row: Dictionary) -> bool: return not dark.call(row)), "%s: brings the internet to everything here" % box, box_fix)
	var switches: Array = of.get("switch", [])
	var switch_fix := "Put one down, give it power, and run a Network Cable to the %s." % box
	if not switches.is_empty():
		switch_fix = "It has no power. Run a power wire to its back." if switches.all(dark) else "It is here. Run a Network Cable to the %s." % box
	add.call("switch", "hood_rp_net_switch", switches.any(wired), "Switch: more sockets, for the front" if shop else "Switch: more sockets, and your racks hang on it", switch_fix)
	var pcs: Array = of.get("pc", [])
	if shop:
		add.call("pc", "", pcs.any(wired), "Back room computer: the office side", "Put a computer in the back room." if pcs.is_empty() else "Run a Network Cable from it to the Office port of the Router, or to an office Switch.")
		var tills: Array = of.get("till", [])
		add.call("till", "", tills.any(wired), "Front till: the computer the shop runs on", "Run a Network Cable from it to a Switch of the front.")
	else:
		add.call("pc", "", pcs.any(func(row: Dictionary) -> bool: return str(row.get("nid", "")) == here and bool(wired.call(row))), "Computer: this one, on a cable", "Run a Network Cable from its front to the Home Hub or a Switch.")
		var racks: Array = of.get("rack", [])
		var cabled := racks.filter(wired).size()
		add.call("racks", "", not racks.is_empty() and cabled == racks.size(), "Racks: your miners and printers" if racks.is_empty() else "Racks: %d of %d on a cable" % [cabled, racks.size()],
			"Put one down when you want machines. One Network Cable from it to a Switch." if racks.is_empty() else "One Network Cable from each to a Switch.")
	var line: Dictionary = view["line"] if view.get("line") is Dictionary else {}
	add.call("broadband", "", bool(line.get("on", false)), "Broadband: $%d, paid once" % int(line.get("price", 150)), "Activate it on the Network Map once the rest is done.")
	return out


## What an item asks at the hardware store, "" for one it does not sell.
static func _price(id: String) -> String:
	if id == "":
		return ""
	var item := ItemDB.get_item(StringName(id))
	return " Hardware store, $%d." % Npc.shop_price(item) if item != null else ""


func _needs() -> void:
	_step = "basic"
	var rows := needs(_view)
	_basic = str(rows)
	var place := "shop" if str(_view.get("pid", "")).begins_with("shop:") else "home"
	var back: Callable = _pick if _joins() else Callable()
	if not _view.get("nodes") is Array:
		_basic = ""   # an empty home needs the same as no answer yet
		_w.show_page("Network Setup Wizard", [_w.words("Asking the network. One moment.")], back, Callable())
		return
	var all: bool = rows.all(func(row: Dictionary) -> bool: return bool(row["ok"]) or row["id"] == "racks")
	var parts: Array = [_w.words("Everything this %s needs is there. A basic network has nothing to set." % place if all else "One network for everything, with nothing to set. You put each thing down and plug it in yourself:")]
	for row: Dictionary in rows:
		var fix := str(row["fix"])
		parts.append(_w.mark_row("Need_" + str(row["id"]), bool(row["ok"]), str(row["text"]) + ("" if fix == "" else "\n" + fix + (_price(str(row["item"])) if fix.begins_with("Put one") else ""))))
	var tools := HFlowContainer.new()
	tools.name = "Tools"
	for tool: Array in [["Again", "Check again", _os.ask.bind("net_view"), true], ["Map", "Network Map", func() -> void: _os.open_program.call_deferred("netmap"), _os.can_open("netmap")],
			["Upgrade", "Upgrade Wizard", func() -> void: _os.open_program.call_deferred("network_upgrade"), _os.can_open("network_upgrade")]]:
		if bool(tool[3]):
			var b: Button = _os.button(tool[1], tool[2], Vector2(146, 32))
			b.name = tool[0]
			tools.add_child(b)
	parts.append(tools)
	if _os.can_open("network_upgrade"):
		parts.append(_w.words("The Upgrade Wizard is for a managed network: it carries more, and you set it up yourself.", _os.TEXT_OFF))
	_w.show_page("What this %s needs" % place, parts, back, _close, "Finish" if all else "Close")


func _bar(text: String, seconds: float, step: String) -> void:
	_step = step
	_then = seconds
	var bar: ProgressBar = _os.progress(Vector2(260, 20))
	bar.max_value = seconds
	_w.show_page(text, [_w.words("One moment."), bar], Callable(), Callable())


func _process(delta: float) -> void:
	if _then <= 0.0:
		return
	_then -= delta
	var bar := _w._page.find_child("Bar", true, false) as ProgressBar
	if bar != null:
		bar.value = bar.max_value - _then
	if _then > 0.0:
		return
	if _step == "look":
		_found()
	elif _step == "card_on":
		_os.ask_for(self, "tunnel_link", {"on": true})
	elif _step == "fitting" or _step == "taking":
		_failed()
	elif _step == "connect":
		_os.ask_for(self, "link_make", {"what": "gang", "name": _name, "shares": _shares} if _what == "gang" else {"what": "pal", "at": _what})


func _failed() -> void:
	_step = "failed"
	_w.show_page("It did not work", [_w.words(_os._note if _os._note != "" else "No answer came.")], _pick, Callable())


## The second slot: a card goes in, the Link goes on and off, the card comes out.
func _slot() -> void:
	_step = "slot"
	_was = str([_card().get("card"), _card().get("on"), _card().get("shut")])
	var by_hand: bool = bool(_card().get("by_hand", false))   # the case opens in the world (parts/pc_open.gd)
	if not bool(_card().get("card", false)) and by_hand:
		_w.show_page("No Tunnel Card in here", [_w.words("Stand up, open the case with the Precision Computing Tools and put the Tunnel Card in a card socket.")], _pick, Callable())
		return
	if not bool(_card().get("card", false)):
		_w.show_page("The second slot is empty", [_w.words("Open the case and push the Tunnel Card in. It takes six seconds. Stay in your chair.")], _pick, _hands.bind("tunnel_fit"), "Fit it")
		return
	var on: bool = bool(_card().get("on", false))
	var out: Button = _os.button("Take the card out", _hands.bind("tunnel_out"), Vector2(170, 32))
	out.name = "TakeOut"
	out.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var says := "The Link is up. HOOD Browser has two more buttons. You must be signed on." if on else "There is a card in the slot. The Link is down."
	var shut := str(_card().get("shut", ""))
	var body: Array = [_w.words(says if shut == "" else shut), _w.words("It is on no map and in no list of this home. Whoever opens the case sees the card.", _os.TEXT_OFF)]
	if by_hand:
		out.free()
	else:
		body.append(out)
	_w.show_page("The KASTEL network", body, _pick,
		(func() -> void: _os.ask_for(self, "tunnel_link", {"on": false})) if on else _bar.bind("Checking your card", 4.0, "card_on"), "Switch off" if on else "Switch on")


func _hands(op: String) -> void:
	_os.ask_for(self, op, {}, true)
	_bar("Working in the case", 7.5, "fitting" if op == "tunnel_fit" else "taking")


func _found() -> void:
	if _what != "gang":
		if bool(_pal().get("on", false)):
			_joined(str(_pal().get("name", "")), "Their Shared folders show the same files.")
		else:
			_step = "check"
			_w.show_page("%s answers" % str(_pal().get("name", "")), [_w.words("Both computers will show the files of both Shared folders. Nothing else is joined.")], _pick, _connect, "Connect")
	elif bool(_gang().get("on", false)):
		_shares = (_gang().get("shares", {}) as Dictionary).duplicate()
		_joined(str(_gang().get("name", "")), "Every member may sit down at this computer and use the Board, the Shelf and the Roster. They see of your home:")
	else:
		_shares = {}
		_call_it()


## It is joined already: what is shared can be changed, and it can be ended.
func _joined(to: String, words: String) -> void:
	_step = "joined"
	var parts: Array = [_w.words(words)]
	if _what == "gang":
		parts.append_array(_ticks())
	var off: Button = _os.button("End the link", func() -> void:
		_os.ask_for(_w._page.find_child("End", true, false), "link_drop", {"what": "gang" if _what == "gang" else "pal", "at": "" if _what == "gang" else _what}, true), Vector2(140, 32))
	off.name = "End"
	off.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parts.append(off)
	var go := _close
	if _what == "gang":
		go = func() -> void:
			_name = str(_got.get("name", ""))
			_connect()
	_w.show_page("Joined to %s" % to, parts, _pick, go, "Save" if _what == "gang" else "Close")


func _call_it() -> void:
	_step = "name"
	if _name == "":
		_name = str(_got.get("name", ""))
	_w.show_page("What is this computer called?", [_w.words("Your gang reads this name in its Roster."), _w.line("name", "Name", _name, 20)], _pick, func() -> void:
		_name = _w.text_of("name").strip_edges()
		if _name.length() < 3:
			_w.say("A name has 3 to 20 letters or digits")
		else:
			_who())


func _ticks() -> Array:
	return SHARES.map(func(row: Array) -> Control:
		return _w.tick(row[0], row[1], bool(_shares.get(row[0], false)), func(on: bool) -> void: _shares[row[0]] = on))


func _who() -> void:
	_step = "who"
	_w.show_page("What may the gang see?", [_w.words("Members always get the Board, the Shelf and the Roster. Nothing of your home, unless you tick it:")] + _ticks()
		+ [_w.words("Never the lease, the bills or your wallets.", _os.TEXT_OFF)], _call_it, _check)


func _check() -> void:
	_step = "check"
	var seen: Array = SHARES.filter(func(row: Array) -> bool: return bool(_shares.get(row[0], false))).map(func(row: Array) -> String: return row[1])
	_w.show_page("Is this right?", [_w.words("%s joins %s." % [_name, str(_gang().get("name", ""))]), _w.words("The gang sees: " + (". ".join(seen) if not seen.is_empty() else "nothing of your home") + "."),
		_w.warning("Crew members will see this computer's name. Choose carefully.")], _who, _connect, "Connect")


func _connect() -> void:
	_bar("Connecting", 3.0, "connect")


func answered(ok: bool, op: String) -> void:
	if op == "tunnel_link":
		if ok:
			_step = "switching"   # the fresh state comes right behind it
		else:
			_failed()
	elif not ok and (op == "tunnel_fit" or op == "tunnel_out"):
		_then = 0.0
		_slot()
	if op == "link_make" and _step == "connect":
		_step = "done"
		if ok:
			_w.show_page("Done", [_w.words("This computer is joined."), _w.words("The new programs lie in STARTUP, Programs, Crew." if _what == "gang" else "Open the Shared Folder to see both.")],
				Callable(), _close, "Finish")
		else:
			_w.show_page("It did not work", [_w.words(_os._note if _os._note != "" else "No answer came.")], _pick, Callable())
	elif op == "link_drop" and ok:
		_what = ""
		_pick()
