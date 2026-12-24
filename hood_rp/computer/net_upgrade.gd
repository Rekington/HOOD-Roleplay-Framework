extends MarginContainer
## HOOD 2000: the Network Upgrade Wizard: what this kind of building needs for a managed network, then one step after the other. It
## guides and checks and does nothing itself (every step names the box, the tool, the port and the setting it needs): cables are plugged by hand in the world, settings are set on the Network Map. The server
## works the steps out (hood_rp_server data/net_upgrade.gd) and sends them as `up` of net_view. MIT License, Copyright (c) 2026
## Rekington. docs/home_network.md, Managed gear.
##
## Opened by itself after the first broadband (netmap_view.gd, args {first: true}), and from the Network Map and the Network Setup Wizard.

const HOME_BUYS := [["box", "Managed Home Hub", "hood_rp_net_mhub"], ["switch", "Managed Switch", "hood_rp_net_mswitch"]]
const SHOP_BUYS := [["box", "Managed Router", "hood_rp_net_mrouter"], ["switch", "Managed Switch", "hood_rp_net_mswitch"]]

const NOW_MOST := 5

var _os
var _w
var _up := {}
var _view := {}               # the net_view it came in
var _at := -1                 # the step on screen, -1 for the page before them
var _first := false
var _heard := false           # an answer came
var _shown := ""              # what the page was made from


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_first = bool(args.get("first", false))
	_w = os._part("os_wizard.gd")
	_w.name = "Wizard"
	add_child(_w)
	_w.begin(os, "network_wizard", _close)
	_needs()
	if not os.net_view.is_empty():
		net_seen(os.net_view)
	_ask.call_deferred()


func open_args(args: Dictionary) -> void:
	_first = bool(args.get("first", false))
	_needs()


func fill_toolbar(_box: HBoxContainer) -> void:
	pass


func refresh(_state: Dictionary) -> void:
	pass   # it has its own answer: net_seen()


func status_text() -> String:
	return ""


func _close() -> void:
	_os.close_window(_os.window_of(self).id, true)


func _ask() -> void:
	_os.ask("net_view")


func net_seen(view: Dictionary) -> void:
	_view = view
	_up = view["up"] if view.get("up") is Dictionary else {}
	if _mark() == _shown and _heard:
		return
	_heard = true
	if _at < 0:
		_needs()
	else:
		_step()


## What the page is made from: the steps, and the ports as they are now.
func _mark() -> String:
	var now: Array = now_lines(_view, str(_steps()[_at].get("id", ""))) if _at >= 0 and _at < _steps().size() else []
	return str([_up, now])


func _steps() -> Array:
	return (_up["steps"] as Array).filter(func(step: Variant) -> bool: return step is Dictionary) if _up.get("steps") is Array else []


func _shop() -> bool:
	return bool(_up.get("shop", false))


func _ok(id: String) -> bool:
	return _steps().any(func(step: Dictionary) -> bool: return str(step.get("id", "")) == id and bool(step.get("ok", false)))


func _row(called: String, ok: bool, text: String) -> HBoxContainer:
	return _w.mark_row(called, ok, text)


# ------------------------------------------------------------------ how it is now

## A port of a Managed Switch in words.
static func port_words(how: Variant) -> String:
	if not how is Array or (how as Array).size() != 2:
		return ""
	if str(how[0]) == "access":
		return "Access %d" % int(how[1])
	if str(how[0]) == "trunk":
		var list: Array = how[1] if how[1] is Array else []
		return "Trunk, all" if list.is_empty() else "Trunk " + ", ".join(PackedStringArray(list.map(func(v: Variant) -> String: return str(int(v)))))
	return "Automatic"


## [{to: the device's row, text: "Rack 2: port 4 of Managed Switch, Access 20", mode}] for every cable in a Managed Switch. Pure.
static func ports_in(view: Dictionary) -> Array:
	var rows := {}
	for row: Variant in (view["nodes"] if view.get("nodes") is Array else []):
		if row is Dictionary:
			rows[str(row.get("nid", ""))] = row
	var out: Array = []
	for edge: Variant in (view["edges"] if view.get("edges") is Array else []):
		if not edge is Array or (edge as Array).size() < 4:
			continue
		for way: Array in [[0, 1, 2], [2, 3, 0]]:
			var box: Dictionary = rows.get(str(edge[way[0]]), {})
			var to: Dictionary = rows.get(str(edge[way[2]]), {})
			var port := int(edge[way[1]])
			if to.is_empty() or not box.get("set_ports") is Array or port < 0 or port >= (box["set_ports"] as Array).size():
				continue
			var how: Variant = box["set_ports"][port]
			out.append({"to": to, "mode": str(how[0]) if how is Array and not (how as Array).is_empty() else "auto",
				"text": "%s: port %d of %s, %s" % [str(to.get("name", "")), port + 1, str(box.get("name", "")), port_words(how)]})
	return out


## How the things a step is about are set and plugged now. Pure.
static func now_lines(view: Dictionary, id: String) -> Array:
	var nodes: Array = (view["nodes"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if view.get("nodes") is Array else []
	var here := str(view.get("here", ""))
	var ports := ports_in(view)
	var texts := func(keep: Callable) -> Array: return ports.filter(keep).map(func(row: Dictionary) -> String: return row["text"])
	var out: Array = []
	match id:
		"box", "switch":
			for row: Dictionary in nodes:
				if bool(row.get("managed", false)) and (str(row.get("kind", "")) == "switch") == (id == "switch"):
					out.append("%s: %s" % [str(row.get("name", "")), {"dark": "no power", "off": "not wired"}.get(str(row.get("state", "")), "wired")])
		"lans":
			for row: Dictionary in nodes:
				if row.get("lans") is Array:
					var list: Array = row["lans"]
					out.append("%s: %s" % [str(row.get("name", "")), "nothing listed yet" if list.is_empty() else "serves " + ", ".join(PackedStringArray(list.map(func(v: Variant) -> String: return str(int(v)))))])
		"trunk":
			out = texts.call(func(row: Dictionary) -> bool: return str(row["to"].get("nid", "")) == here)
			if out.is_empty():
				out.append("This computer hangs on no Managed Switch.")
		"racks":
			out = texts.call(func(row: Dictionary) -> bool: return str(row["to"].get("kind", "")) == "rack" and int(row["to"].get("vlan", 10)) == 10 and not bool(row["to"].get("managed", false)))
		"way":
			out = texts.call(func(row: Dictionary) -> bool: return ["hub", "router"].has(str(row["to"].get("kind", ""))))
		"ports":
			out = texts.call(func(row: Dictionary) -> bool: return row["mode"] == "auto")
		"meet":
			for row: Dictionary in nodes:
				if str(row.get("wrong", "")) != "":
					out.append("%s: %s" % [str(row.get("name", "")), str(row["wrong"])])
				elif str(row.get("kind", "")) == "rack" and int(row.get("used", 0)) > 0 and not bool(row.get("reach", false)):
					out.append("%s: this computer does not reach it" % str(row.get("name", "")))
	if out.size() > NOW_MOST:
		out = out.slice(0, NOW_MOST) + ["and %d more" % (out.size() - NOW_MOST)]
	return out


static func _price(id: String) -> String:
	var item := ItemDB.get_item(StringName(id))
	return ", $%d" % Npc.shop_price(item) if item != null else ""


func _gains() -> String:
	var out := PackedStringArray()
	for row: Variant in (_up["gains"] if _up.get("gains") is Array else []):
		if row is Array and (row as Array).size() == 3:
			out.append("%s %d, not %d" % [str(row[0]), int(row[2]), int(row[1])])
	return "%s.%s" % [". ".join(out), "" if _shop() else " Racks in a VLAN of their own make more."]


# ------------------------------------------------------------------ the pages

## What this kind of building needs, before anything is bought.
func _needs() -> void:
	_at = -1
	_shown = _mark()
	var place := "shop" if _shop() else "home"
	if _steps().is_empty():
		_w.show_page("Network Upgrade Wizard", [_w.words("Only who runs this network can upgrade it." if _heard else "Asking the network. One moment.")], Callable(), Callable())
		return
	if bool(_up.get("managed", false)):
		_w.show_page("This %s is managed" % place, [_w.words("Every step holds. This network may carry more now:"), _w.words(_gains())], Callable(), _go.bind(0), "See steps")
		return
	var parts: Array = [_w.words("Your basic network is done. It works as it is and may stay so." if _first else "The basic network works as it is. A managed one carries more:"), _w.words(_gains()),
		_w.words("What was found of it in this %s:" % place)]
	for buy: Array in (SHOP_BUYS if _shop() else HOME_BUYS):
		parts.append(_row("Need_" + buy[0], _ok(buy[0]), buy[1] + ("" if _ok(buy[0]) else _price(buy[2]) + ", hardware store")))
	for step: Dictionary in _steps():
		if not ["box", "switch"].has(str(step.get("id", ""))):
			parts.append(_row("Need_" + str(step.get("id", "")), bool(step.get("ok", false)), str(step.get("text", ""))))
	parts.append(_w.warning("You set managed gear up by hand. Until that is done it does no more than a plain one."))
	_w.show_page("Managed network", parts, Callable(), func() -> void: _go(_missing()), "Upgrade")


func _missing() -> int:
	var steps := _steps()
	for i: int in steps.size():
		if not bool(steps[i].get("ok", false)):
			return i
	return 0


func _go(at: int) -> void:
	_at = at
	_step()


## One step: does it hold, and what to do when it does not. Next only when it does.
func _step() -> void:
	_shown = _mark()
	var steps := _steps()
	if _at >= steps.size():
		if steps.is_empty() or not steps.all(func(row: Dictionary) -> bool: return bool(row.get("ok", false))):
			_needs()   # something came loose meanwhile
			return
		_w.show_page("It is done", [_w.words("This network is managed. It may carry more now:"), _w.words(_gains()), _w.words("Change something and the wizard shows you what is missing.", _os.TEXT_OFF)],
			_go.bind(_at - 1), _close, "Finish")
		return
	var step: Dictionary = steps[_at]
	var ok := bool(step.get("ok", false))
	var parts: Array = [_row("Now", ok, str(step.get("text", "")))]
	if not ok:
		parts.append(_w.words(str(step.get("fix", ""))))
	for need: Variant in (step["needs"] if step.get("needs") is Array else []):
		if need is Array and (need as Array).size() == 2:
			parts.append(_w.head_row("Need_" + str(need[0]), str(need[0]), str(need[1]), 56.0, _os.TEXT))
	var now := now_lines(_view, str(step.get("id", "")))
	if not now.is_empty():
		parts.append(_w.head_row("NowSet", "Now", "\n".join(PackedStringArray(now)), 56.0, _os.TEXT))
	var row := HBoxContainer.new()
	row.name = "Tools"
	row.add_theme_constant_override(&"separation", 6)
	var again: Button = _os.button("Check again", _ask, Vector2(130, 32))
	again.name = "Again"
	row.add_child(again)
	if _os.can_open("netmap"):
		var map: Button = _os.button("Network Map", func() -> void: _os.open_program.call_deferred("netmap"), Vector2(130, 32))
		map.name = "Map"
		row.add_child(map)
	parts.append(row)
	_w.show_page("Step %d of %d" % [_at + 1, steps.size()], parts, _needs if _at == 0 else _go.bind(_at - 1), _go.bind(_at + 1) if ok else Callable())
