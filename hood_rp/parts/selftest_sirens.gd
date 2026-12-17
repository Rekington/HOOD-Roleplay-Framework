extends Node
## Tester checks for the police sirens (parts/sirens.gd, J79), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Docs: docs/sirens.md. Same shape as parts/selftest_npcexits.gd.
##
## Inert for players: it only answers run_check(), and only when the game was started with --hood-rp-selftest.
## The tester is headless: these look at state (players, buses, streams), nobody listens. They use stand-in cars (plain
## nodes with the same members, only on this client), since a police car is rarely about.
##
## Checks (CHECKS, normal and officer mode):
##   siren_files          wail and yelp load, 1 to 10 s, peak between 0.5 and 0.95, looped over their whole length,
##                        small step from the end into the start.
##   siren_game_state     the game's car still has net_siren, has_siren, is_wrecked, is_occupant and cabin_offset, and
##                        the game has no siren sound of its own yet (then ours would stack on it: FAIL says so).
##   siren_follows_lights off: silent; on: one playing siren on the car; still the same one later; off and on again in
##                        one go: still one; off: gone; on and the car freed: forgotten.
##   siren_bus            outside on Sfx; in the car on our cabin bus, which sends to Sfx and has its low pass, and
##                        quieter; out again back on Sfx.
##   siren_cap            more cars than MAX_PLAYING: that many play, the nearest; one past RANGE stays silent.

const CHECKS := ["siren_files", "siren_game_state", "siren_follows_lights", "siren_bus", "siren_cap"]
const SELFTEST_ARG := "--hood-rp-selftest="
const SETTLE := 0.7                   # longer than one look at the cars plus the fade


## What parts/sirens.gd reads of a car.
class StandIn extends Node3D:
	var net_siren := false
	var cabin_offset := Vector3.UP
	var rider := false

	func has_siren() -> bool:
		return true

	func is_wrecked() -> bool:
		return false

	func is_occupant(_peer: int) -> bool:
		return rider


var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var part := _part()
	if part == null:
		return _fail("parts/sirens.gd is not loaded")
	var out: Dictionary = {}
	match check:
		"siren_files":
			out = _check_files(part)
		"siren_game_state":
			out = _check_game_state()
		"siren_follows_lights":
			out = await _check_follows(part)
		"siren_bus":
			out = await _check_bus(part)
		"siren_cap":
			out = await _check_cap(part)
		_:
			out = _fail("no check named %s" % check)
	_clear(part)
	return out


# ------------------------------------------------------------------ checks

func _check_files(part: Node) -> Dictionary:
	var data := {}
	var bad: Array = []
	for tone: StringName in _const(part, "TONES"):
		var wav: AudioStreamWAV = part.call(&"stream_of", tone)
		if wav == null:
			bad.append("%s did not load" % tone)
			continue
		var pcm := wav.data
		var frames := pcm.size() >> 1
		var peak := 0
		for i in range(0, pcm.size(), 2):
			peak = maxi(peak, absi(pcm.decode_s16(i)))
		var step: int = absi(pcm.decode_s16(0) - pcm.decode_s16(pcm.size() - 2))
		var length := wav.get_length()
		data[String(tone)] = {"seconds": length, "rate": wav.mix_rate, "peak": peak / 32768.0, "seam": step / 32768.0}
		if length < 1.0 or length > 10.0:
			bad.append("%s is %.2f s long" % [tone, length])
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD or wav.loop_begin != 0 or wav.loop_end != frames:
			bad.append("%s does not loop over its whole length" % tone)
		if peak < 16384 or peak > 31130:
			bad.append("%s peaks at %.2f" % [tone, peak / 32768.0])
		if step > 6554:
			bad.append("%s jumps %.2f at the loop" % [tone, step / 32768.0])
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), data)
	return _pass("wail and yelp load and loop", data)


func _check_game_state() -> Dictionary:
	var script: Script = Vehicle
	var names := {}
	for row: Dictionary in script.get_script_property_list() + script.get_script_method_list():
		names[String(row.get("name", ""))] = true
	var missing: Array = []
	for member: String in ["net_siren", "has_siren", "is_wrecked", "is_occupant", "cabin_offset"]:
		if not names.has(member):
			missing.append(member)
	if not missing.is_empty():
		return _fail("the game's car lost %s: sirens stay silent" % ", ".join(PackedStringArray(missing)))
	var own: Array = []
	var library: Variant = Sfx.get(&"_library")
	if library is Dictionary:
		for id: Variant in library:
			if String(id).to_lower().contains("siren"):
				own.append(String(id))
	if not own.is_empty():
		return _fail("the game now has a siren sound (%s): ours would play on top of it" % ", ".join(
			PackedStringArray(own)))
	return _pass("the car's siren switch is there, the game has no siren sound of its own")


func _check_follows(part: Node) -> Dictionary:
	if not net.active:
		return _fail("RP is not active")
	var car := _car(part, 5.0)
	await _wait(SETTLE)
	if part.call(&"player_of", car) != null or _sirens_on(car) != 0:
		return _fail("a car with its lights off has a siren")
	car.net_siren = true
	await _wait(SETTLE)
	var first: AudioStreamPlayer3D = part.call(&"player_of", car)
	if first == null or not first.playing or first.get_parent() != car:
		return _fail("lights on: no siren playing on the car")
	if first.stream != part.call(&"stream_of", &"wail"):
		return _fail("lights on: it does not play the wail")
	await _wait(SETTLE)
	if part.call(&"player_of", car) != first or _sirens_on(car) != 1:
		return _fail("lights still on: %d siren players on the car, want the same one" % _sirens_on(car))
	car.net_siren = false
	part.call(&"_refresh")
	car.net_siren = true
	part.call(&"_refresh")
	if _sirens_on(car) != 1:
		return _fail("off and on at once: %d siren players on the car" % _sirens_on(car))
	car.net_siren = false
	await _wait(SETTLE)
	if part.call(&"player_of", car) != null or _sirens_on(car) != 0:
		return _fail("lights off: the siren is still there")
	car.net_siren = true
	await _wait(SETTLE)
	var before := int(part.call(&"playing_count"))
	car.free()
	await _wait(SETTLE)
	var after := int(part.call(&"playing_count"))
	if after >= before:
		return _fail("the car is gone, its siren is still counted (%d, then %d)" % [before, after])
	return _pass("one siren with the lights, none without, none left of a car that is gone")


func _check_bus(part: Node) -> Dictionary:
	if not net.active:
		return _fail("RP is not active")
	var cabin: StringName = _const(part, "CABIN_BUS")
	var car := _car(part, 5.0)
	car.net_siren = true
	await _wait(SETTLE)
	var p: AudioStreamPlayer3D = part.call(&"player_of", car)
	if p == null:
		return _fail("no siren on the car")
	var loud := p.max_db
	if p.bus != &"Sfx":
		return _fail("outside it plays on %s, want Sfx" % p.bus)
	car.rider = true
	await _wait(SETTLE)
	var idx := AudioServer.get_bus_index(cabin)
	if p.bus != cabin or idx < 0:
		return _fail("in the car it plays on %s, want %s" % [p.bus, cabin])
	if AudioServer.get_bus_send(idx) != &"Sfx" or AudioServer.get_bus_effect_count(idx) != 1 \
			or not AudioServer.get_bus_effect(idx, 0) is AudioEffectLowPassFilter:
		return _fail("the cabin bus sends to %s with %d effect(s)" % [AudioServer.get_bus_send(idx),
			AudioServer.get_bus_effect_count(idx)])
	if p.max_db >= loud:
		return _fail("in the car it is not quieter (%.1f dB, outside %.1f dB)" % [p.max_db, loud])
	car.rider = false
	await _wait(SETTLE)
	if p.bus != &"Sfx":
		return _fail("out of the car again it plays on %s" % p.bus)
	return _pass("Sfx outside, %s (to Sfx) in the car" % cabin)


func _check_cap(part: Node) -> Dictionary:
	if not net.active:
		return _fail("RP is not active")
	for real: Node in get_tree().get_nodes_in_group(&"vehicle"):
		if bool(part.call(&"_siren_on", real)):
			return _skip("a real car has its siren on, it would take a place")
	var most := int(_const(part, "MAX_PLAYING"))
	var cars: Array = []
	for i in range(most + 2, 0, -1):   # the furthest first
		var car := _car(part, 20.0 * i)
		car.net_siren = true
		cars.push_front(car)
	await _wait(SETTLE)
	var heard: Array = []
	for i in cars.size():
		if part.call(&"player_of", cars[i]) != null:
			heard.append(i)
	if heard != range(most):
		return _fail("cars %s play, want the nearest %d" % [heard, most])
	for car: StandIn in cars:
		car.net_siren = false
	var far := _car(part, float(_const(part, "RANGE")) + 60.0)
	far.net_siren = true
	await _wait(SETTLE)
	if part.call(&"player_of", far) != null:
		return _fail("a siren out of range plays")
	return _pass("the nearest %d of %d play, none out of range" % [most, cars.size()])


# ------------------------------------------------------------------ helpers

func _part() -> Node:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("sirens") as Node if views is Dictionary else null


func _const(part: Node, what: String) -> Variant:
	return (part.get_script() as Script).get_script_constant_map().get(what)


## A stand-in car `away` metres over this player's head.
func _car(part: Node, away: float) -> StandIn:
	var car := StandIn.new()
	add_child(car)
	car.global_position = (part.call(&"ear") as Vector3) + Vector3.UP * away
	(part.get(&"test_cars") as Array).append(car)
	return car


func _clear(part: Node) -> void:
	for car: Variant in part.get(&"test_cars"):
		if is_instance_valid(car):
			(car as Node).queue_free()
	(part.get(&"test_cars") as Array).clear()


func _sirens_on(car: Node) -> int:
	var count := 0
	for child: Node in car.get_children():
		if child is AudioStreamPlayer3D and not child.is_queued_for_deletion():
			count += 1
	return count


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
