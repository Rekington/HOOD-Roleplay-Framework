extends MarginContainer
## HOOD 2000: the Network Setup Wizard: joins this computer to the owner's gang, or its Shared folder to another computer of
## theirs in the same home, and ends that again. The server (modules/gang_terminal.gd) looks at everything once more. MIT
## License, Copyright (c) 2026 Rekington. Design 17.1.
##
## Its first page for a basic network ("basic"; args {basic: true}, opened by itself on the Network Map of a place with no box yet): what
## was found and what is missing, how much it holds, and the button to managed networking (net_upgrade.gd). Then one page for each thing
## that is missing; the last one activates the broadband. It reads `net_view` (docs/home_network.md): boxes are bought, powered and
## plugged in the world.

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
var _at := 0                  # the job on screen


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
	if _step == "basic" and _basic != _mark():
		_needs()
	elif _step == "job" and _basic != _mark():
		_fix(_at)
	elif _step == "what":
		_pick()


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
	_w.show_page("Network Setup Wizard", [_w.words("It checks the network here and takes you through what is missing." if _nets() else "It joins this computer to others."),
		_w.words("It also joins this computer to your gang, or to another computer of yours in this home.")], Callable(), _pick)


func _pick() -> void:
	_step = "what"
	var gang := _gang()
	var title := "My gang"
	if str(gang.get("name", "")) != "":
		title = "My gang: %s%s" % [str(gang["name"]), ", joined" if bool(gang.get("on", false)) else ""]
	var rows: Array = [["gang", title, str(gang.get("why", "")) if not _got.is_empty() else "Asking"]]
	if _os.can_open("network_upgrade"):
		rows.push_front(["upgrade", "Managed network: %s" % ("set up" if _view.get("up") is Dictionary and bool(_view["up"].get("managed", false)) else "carries more")])
	if _nets():
		var missing := needs(_view).filter(func(row: Dictionary) -> bool: return not bool(row["ok"]) and not bool(row["opt"])).size()
		rows.push_front(["basic", "Basic network" + ("" if not _view.get("nodes") is Array else (": complete" if missing == 0 else ": %d missing" % missing))])
	for p: Dictionary in _pals():
		rows.append([str(p.get("at", "")), "Mine: %s%s" % [str(p.get("name", "")), ", joined" if bool(p.get("on", false)) else ""]])
	if _pals().is_empty():
		rows.append(["none", "Another computer of mine", "You have no other one set up in this home"])
	var card := _card()
	if bool(card.get("card", false)):
		rows.append(["card", "The KASTEL network: %s" % ("up" if bool(card["on"]) else "down")])
	elif bool(card.get("has", false)):
		rows.append(["card", "The KASTEL network: your Tunnel Card is not in yet"])
	if not rows.any(func(row: Array) -> bool: return row[0] == _what and (row.size() < 3 or row[2] == "")):
		_what = ""
	_w.show_page("What do you want to set up?", [_os.radios(rows, _what, func(id: String) -> void:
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

## What a basic network is made of and what of it was found: [{id, item, ok, opt, text, fix}], from a net_view. `opt`: it works without. Pure.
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
	var add := func(id: String, item: String, ok: bool, text: String, fix: String, opt := false) -> void:
		out.append({"id": id, "item": item, "ok": ok, "opt": opt and not ok, "text": text, "fix": "" if ok else fix})
	var box := "Router" if shop else "Home Hub"
	var boxes: Array = of.get("router" if shop else "hub", [])
	var on_slot: Array = boxes.filter(func(row: Dictionary) -> bool: return str(row.get("nid", "")) == first)
	var box_ok: bool = on_slot.any(func(row: Dictionary) -> bool: return not dark.call(row))
	var box_now := "found, and working"
	var box_fix := "Put one down, run a power wire to its back, and a Network Cable from the internet slot into its line port."
	if boxes.is_empty():
		box_now = "not found"
	elif on_slot.is_empty():
		box_now = "found, not on the internet slot"
		box_fix = "It is here. Run a Network Cable from the internet slot into its line port."
	elif not box_ok:
		box_now = "found, no power"
		box_fix = "It has no power. Run a power wire to its back."
	add.call("box", "hood_rp_net_router" if shop else "hood_rp_net_hub", box_ok, "%s: %s" % [box, box_now], box_fix)
	var switches: Array = of.get("switch", [])
	var racks: Array = of.get("rack", [])
	var switch_now := "%d found, and working" % switches.filter(wired).size()
	var switch_fix := "Put one down, give it power, and run a Network Cable to the %s." % box
	if switches.is_empty():
		switch_now = "not found"
	elif switches.all(dark):
		switch_now = "found, no power"
		switch_fix = "It has no power. Run a power wire to its back."
	elif not switches.any(wired):
		switch_now = "found, not connected"
		switch_fix = "It is here. Run a Network Cable to the %s." % box
	add.call("switch", "hood_rp_net_switch", switches.any(wired), "Switch: %s" % switch_now, switch_fix, not shop and racks.is_empty())
	var pcs: Array = of.get("pc", [])
	if shop:
		add.call("pc", "", pcs.any(wired), "Back room computer: %s" % ("on the network" if pcs.any(wired) else ("not found" if pcs.is_empty() else "found, not connected")),
			"Put a computer in the back room." if pcs.is_empty() else "Run a Network Cable from it to the Office port of the Router, or to an office Switch.")
		var tills: Array = of.get("till", [])
		add.call("till", "", tills.any(wired), "Front till: %s" % ("on the network" if tills.any(wired) else ("not found" if tills.is_empty() else "found, not connected")),
			"Run a Network Cable from it to a Switch of the front.")
	else:
		var mine: Array = pcs.filter(func(row: Dictionary) -> bool: return str(row.get("nid", "")) == here)
		var on := mine.any(wired)
		add.call("pc", "", on, "This computer: %s" % (("on Wi-Fi, its cable is down" if mine.any(func(row: Dictionary) -> bool: return str(row.get("air", "")) == "on") else "on the network") if on else "not connected"),
			"Run a Network Cable from its front to the Home Hub or a Switch.")
		var cabled := racks.filter(wired).size()
		add.call("racks", "", not racks.is_empty() and cabled == racks.size(), "Racks: none here" if racks.is_empty() else "Racks: %d of %d connected" % [cabled, racks.size()],
			"Put one down when you want miners or printers." if racks.is_empty() else "One Network Cable from each to a Switch.", racks.is_empty())
	var cards: Array = pcs.filter(func(row: Dictionary) -> bool: return row.has("air") and (shop or str(row.get("nid", "")) == here))
	if not cards.is_empty():
		var in_it: bool = cards.any(func(row: Dictionary) -> bool: return str(row["air"]) != "")
		add.call("wifi", "hood_rp_wifi", in_it, "Wireless Card: %s" % ("in the computer. Wi-Fi takes over if the cable fails" if in_it else "not in the computer"),
			"Put one in a card socket, and Wi-Fi takes over when the cable fails.", true)
	var line: Dictionary = view["line"] if view.get("line") is Dictionary else {}
	add.call("broadband", "", bool(line.get("on", false)), "Broadband: %s" % ("active" if bool(line.get("on", false)) else "not active, $%d once" % int(line.get("price", 150))), "It is the last step. You pay once, at this computer.")
	return out


## What there is to do, one page each: the server's own steps for this computer, then a Switch, till or racks it left out, broadband last. Pure.
static func jobs(view: Dictionary) -> Array:
	var out: Array = (view["steps"] as Array).filter(func(step: Variant) -> bool: return step is Dictionary and str(step.get("id", "")) != "broadband") if view.get("steps") is Array else []
	var known := not out.is_empty()
	var last := {}
	for row: Dictionary in needs(view):
		if row["id"] == "broadband":
			last = row
		elif not bool(row["opt"]) and row["id"] != "wifi" and not (known and ["box", "pc"].has(str(row["id"]))):
			out.append(row)
	out.append(last)
	return out


static func is_ready(view: Dictionary) -> bool:
	return needs(view).all(func(row: Dictionary) -> bool: return bool(row["ok"]) or bool(row["opt"]))


## "It holds 3 Switches, 40 devices and 60 cables. You use 1, 5 and 6.", "" without the numbers. Pure.
static func room(view: Dictionary) -> String:
	var up: Dictionary = view["up"] if view.get("up") is Dictionary else {}
	var gains: Array = (up["gains"] as Array).filter(func(row: Variant) -> bool: return row is Array and (row as Array).size() == 3) if up.get("gains") is Array else []
	if gains.size() != 3 or not view.get("nodes") is Array or not view.get("edges") is Array:
		return ""
	var nodes: Array = (view["nodes"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary)
	var at := 2 if bool(up.get("managed", false)) else 1
	return "It holds %d Switches, %d devices and %d cables. You use %d, %d and %d." % [int(gains[0][at]), int(gains[1][at]), int(gains[2][at]),
		nodes.filter(func(row: Dictionary) -> bool: return str(row.get("kind", "")) == "switch").size(), nodes.size(), (view["edges"] as Array).size()]


## What an item asks at the hardware store, "" for one it does not sell.
static func _price(id: String) -> String:
	if id == "":
		return ""
	var item := ItemDB.get_item(StringName(id))
	return " Hardware store, $%d." % Npc.shop_price(item) if item != null else ""


## The check list: what was found here, before anything is done.
func _needs() -> void:
	_step = "basic"
	var rows := needs(_view)
	_basic = _mark()
	var back: Callable = _pick if _joins() else Callable()
	if not _view.get("nodes") is Array:
		_basic = ""   # an empty home needs the same as no answer yet
		_w.show_page("Network Setup Wizard", [_w.words("Asking the network. One moment.")], back, Callable())
		return
	var all := is_ready(_view)
	var missing := rows.filter(func(row: Dictionary) -> bool: return not bool(row["ok"]) and not bool(row["opt"])).size()
	var parts: Array = [_w.words("Everything it needs is there. A basic network has nothing to set." if all else "This is what was found. %s missing. Next goes through it, one step at a time." % ("One thing is" if missing == 1 else "%d things are" % missing))]
	for row: Dictionary in rows:
		var called := "Need_" + str(row["id"])
		if bool(row["opt"]):   # it works without
			parts.append(_w.head_row(called, "Extra", "%s\n%s%s" % [row["text"], row["fix"], _price(str(row["item"]))], 52.0, _os.TEXT_OFF))
		else:
			parts.append(_w.head_row(called, "Yes" if bool(row["ok"]) else "No", str(row["text"]), 52.0, _os.GOOD if bool(row["ok"]) else _os.BAD))
	var holds := room(_view)
	if holds != "":
		var said: Label = _w.words(holds + ("" if bool((_view["up"] as Dictionary).get("managed", false)) else " For more it takes managed networking: a managed %s, a Managed Switch and managed racks." % ("Router" if _is_shop() else "Home Hub")))
		said.name = "Room"
		parts.append(said)
	parts.append(_tools(true))
	_w.show_page("Basic network", parts, back, _close if all else _fix.bind(_first_job()), "Finish" if all else "Next")


func _is_shop() -> bool:
	return str(_view.get("pid", "")).begins_with("shop:")


## What the pages of the basic network are made from.
func _mark() -> String:
	return str([needs(_view), jobs(_view), room(_view)])


func _tools(more := false) -> HFlowContainer:
	var tools := HFlowContainer.new()
	tools.name = "Tools"
	for tool: Array in [["Again", "Check again", _os.ask.bind("net_view"), true], ["Map", "Network Map", func() -> void: _os.open_program.call_deferred("netmap"), _os.can_open("netmap")],
			["Upgrade", "Managed network", func() -> void: _os.open_program.call_deferred("network_upgrade"), more and _os.can_open("network_upgrade")]]:
		if bool(tool[3]):
			var b: Button = _os.button(tool[1], tool[2], Vector2(160 if tool[0] == "Upgrade" else 130, 32))
			b.name = tool[0]
			tools.add_child(b)
	return tools


## The first job from `at` on that is not done, -1 for none.
func _first_job(at := 0) -> int:
	var list := jobs(_view)
	for i: int in range(at, list.size()):
		if not bool(list[i]["ok"]):
			return i
	return -1


## One thing that is missing. Next goes on when it is there; the last one buys the broadband.
func _fix(at: int) -> void:
	var list := jobs(_view)
	if at < 0 or at >= list.size():
		_needs()
		return
	_step = "job"
	_at = at
	_basic = _mark()
	var row: Dictionary = list[at]
	var ok := bool(row["ok"])
	var parts: Array = [_w.mark_row("Now", ok, str(row["text"]))]
	if not ok:
		var fix := str(row["fix"])
		parts.append(_w.words(fix + (_price(_item_of(str(row["id"]))) if fix.contains("Buy one") or fix.begins_with("Put one") else "")))
		if row["id"] != "broadband":
			parts.append(_w.words("Do it in the world, then press Check again. This page also notices by itself.", _os.TEXT_OFF))
	parts.append(_tools())
	var go := Callable()
	var word := "Next"
	if ok:
		go = _on.bind(at)
	elif row["id"] == "broadband" and _first_job() == at:
		word = "Activate"
		go = func() -> void: _os.ask_for(self, "net_broadband")
	_w.show_page("Step %d of %d" % [at + 1, list.size()], parts, _needs, go, word)


## On to the next thing that is missing, before or after this one; the check list when all is there.
func _on(at: int) -> void:
	var next := _first_job(at + 1)
	_fix(next if next >= 0 else _first_job())


func _item_of(id: String) -> String:
	return str({"box": "hood_rp_net_router" if _is_shop() else "hood_rp_net_hub", "switch": "hood_rp_net_switch"}.get(id, ""))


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
		_w.show_page("No Tunnel Card in here", [_w.words("Open the case and push the Tunnel Card in. It takes six seconds. Stay in your chair.")], _pick, _hands.bind("tunnel_fit"), "Fit it")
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
	if op == "net_broadband":
		if ok:
			_os.ask("net_view")
		else:
			_w.say(_os._note if _os._note != "" else "No answer came.")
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
