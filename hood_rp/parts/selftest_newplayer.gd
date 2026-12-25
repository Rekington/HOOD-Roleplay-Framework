extends Node
## Tester checks for somebody who comes in for the first time, run by parts/selftest.gd. MIT, by Rekington.
## Inert for players.
##
## Checks:
##   newplayer_window    the character window on low screens and big UI scales, with the word bank full: CREATE CHARACTER is
##                       on the screen, and the form above it scrolls to its last line (2026-12-25: nobody new could get in).
##   newplayer_describe  the same for "How you look" and SAVE DESCRIPTION.
##   newplayer_map       another player's body in the world gives no arrow on the map; ours stays, and the city's own places too.
##   newplayer_cheats    a player asks the server for the game's own cheats (money, an item) as a cheat mod would: nothing comes.

const CHECKS := ["newplayer_window", "newplayer_describe", "newplayer_map", "newplayer_cheats"]
const CREATE := &"hood_rp_char_create"
const DESCRIBE := &"hood_rp_describe"
const SCALES := [1.0, 1.25, 1.5, 2.0]
const CHEAT_CASH := 777

var hood
var net: Node


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"newplayer_window":
			return await _window(CREATE, "CREATE CHARACTER")
		"newplayer_describe":
			return await _window(DESCRIBE, "SAVE DESCRIPTION")
		"newplayer_map":
			return await _map()
		"newplayer_cheats":
			return await _cheats()
	return _out("fail", "no such check: %s" % check)


func _out(status: String, detail: String, data := {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _find(from: Node, test: Callable) -> Node:
	for n: Node in from.find_children("*", "", true, false):
		if bool(test.call(n)):
			return n
	return null


func _window(id: StringName, button_text: String) -> Dictionary:
	var root := get_tree().root
	var was := root.content_scale_factor
	hood.ui.open(id)
	await _ticks(10)
	var w := UIManager.find_window(id) as Control
	if w == null or not bool(w.get(&"is_open")):
		return _out("fail", "%s did not open" % id)
	var fit := _find(w, func(n: Node) -> bool: return n is ScrollContainer and n.has_method(&"watch")) as ScrollContainer
	var button := _find(w, func(n: Node) -> bool: return n is Button and (n as Button).text == button_text) as Control
	var search := _find(w, func(n: Node) -> bool: return n is LineEdit and (n as LineEdit).max_length == 24) as LineEdit
	var bad := PackedStringArray()
	var seen := []
	if fit == null or button == null or search == null:
		bad.append("parts missing: scroll %s, button %s, word search %s" % [fit != null, button != null, search != null])
	else:
		for scale: float in SCALES:
			root.content_scale_factor = scale
			for word: String in ["", "a"]:
				search.text = word
				search.text_changed.emit(word)
				await _ticks(8)
				var screen := w.get_global_rect()
				var at := button.get_global_rect()
				fit.scroll_vertical = 100000
				await _ticks(2)
				var last := (fit.get(&"inner") as Control).get_global_rect().end.y
				var row := {"scale": scale, "word": word, "screen": screen.size, "button": at, "form": fit.size.y,
					"needs": (fit.get(&"inner") as Control).size.y}
				seen.append(row)
				if at.size.y < 8.0 or not screen.encloses(at):
					bad.append("x%s '%s': the button is at %s on a screen of %s" % [scale, word, at, screen.size])
				if last > fit.get_global_rect().end.y + 1.0:
					bad.append("x%s '%s': the form does not scroll to its end" % [scale, word])
				fit.scroll_vertical = 0
	root.content_scale_factor = was
	hood.ui.close(id)
	await _ticks(5)
	if not bad.is_empty():
		return _out("fail", "; ".join(bad), {"seen": seen})
	return _out("pass", "on the screen at %d scales, lowest screen %s" % [SCALES.size(), (seen.back() as Dictionary)["screen"]], {"seen": seen})


## The arrows the map draws for bodies in the world: only ours.
func _map() -> Dictionary:
	var map := UIManager.find_window(&"map")
	var me: Object = UIManager.local_player
	if map == null or me == null:
		return _out("fail", "no map window or no body")
	map.call(&"_rebuild_pins")
	var others := 0
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		others += int(node != me)
	var first := _arrows(map)
	if first.size() != 1 or first[0] != "You":
		return _out("fail", "%d other players in the world, arrows on the map: %s" % [others, first])
	var pins: int = (map.get(&"_pins") as Array).size()
	return _out("pass", "%d others in the world, one arrow: you; %d pins in all" % [others, pins], {"others": others})


func _arrows(map: Object) -> Array:
	var out := []
	for pin: Variant in map.get(&"_pins"):
		if is_instance_valid(pin) and StringName((pin.get(&"mark") as Dictionary).get("kind", &"")) == &"player":
			out.append(String((pin as Node).get_meta(&"body", "?")))
	return out


func _cheats() -> Dictionary:
	var dev := get_node_or_null(^"/root/Dev")
	var player: Object = UIManager.local_player
	if dev == null or player == null or not dev.has_method(&"_rpc_request"):
		return _out("fail", "no cheat door or no body to try with")
	var bag: Object = player.get(&"inventory")
	var cash: int = int(bag.call(&"count_of", GameState.CASH_ID))
	var picks: int = int(bag.call(&"count_of", &"lockpick"))
	Callable(dev, &"_rpc_request").rpc_id(1, &"money", [CHEAT_CASH])
	Callable(dev, &"_rpc_request").rpc_id(1, &"item", [&"lockpick", 1])
	await get_tree().create_timer(3.0).timeout
	var got: int = int(bag.call(&"count_of", GameState.CASH_ID)) - cash
	var picks_got: int = int(bag.call(&"count_of", &"lockpick")) - picks
	if got > 0 or picks_got > 0:
		return _out("fail", "the server gave a cheating player $%d and %d picks" % [got, picks_got])
	return _out("pass", "asked for $%d and a lockpick: got nothing" % CHEAT_CASH, {"cash": cash})
