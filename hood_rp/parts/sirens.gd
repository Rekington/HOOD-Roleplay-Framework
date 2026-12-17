extends Node
## Police sirens (J79, docs/sirens.md). Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE).
##
## The game's police cars have flashing lights and one switch for them (the right mouse while driving), but no siren
## sound at all. This part adds it: a car whose switch is on (the game's own synced `net_siren`) wails from its roof.
## It only listens to that state: it sends nothing, asks the server nothing and changes nothing in the car.
##
## - Sounds: assets/sirens/wail.wav and yelp.wav, made by tools/make_sirens.py (no recording, our own work). Every car
##   plays DEFAULT_TONE today; `tone_of` is the one place to choose another.
## - Outside: in the world, on the game's Sfx bus (the player's effects volume), dull and quiet with distance,
##   silent past RANGE. No Doppler: the game's cars use none.
## - The car you sit in: quieter, through our bus CABIN_BUS (a low pass that sends to Sfx), as the game does for the car
##   radio's own bus.
## - One player per car, a child of the car (so it goes with the car), MAX_PLAYING cars at once, nearest first.
##
## Game parts used, every one guarded (a renamed one means no siren, never an error): group "vehicle", vehicle.gd
## `net_siren`, has_siren(), is_wrecked(), is_occupant(peer), `cabin_offset`; UIManager.local_player.

const MOD := "hood_rp"
const DIR := "assets/sirens"
const TONES: Array[StringName] = [&"wail", &"yelp"]
const DEFAULT_TONE := &"wail"
const CHECK_EVERY := 0.2              # seconds between two looks at the cars
const MAX_PLAYING := 4
const RANGE := 220.0                  # metres
const KEEP_BONUS := 12.0              # a siren already playing counts this much nearer, so two cars don't swap
const UNIT_SIZE := 18.0
const VOLUME_DB := -4.0
const MAX_DB := -6.0                  # the loudest it gets, right beside the car
const CABIN_MAX_DB := -15.0           # the same for who sits in it
const FAR_CUTOFF_HZ := 4000.0
const FAR_FILTER_DB := -18.0
const ROOF := Vector3(0.0, 0.8, 0.0)  # above the cabin's middle
const FADE := 0.12
const NODE_NAME := "HoodRpSiren"
const SFX_BUS := &"Sfx"
const CABIN_BUS := &"HoodRpSirenCabin"
const CABIN_CUTOFF_HZ := 1500.0

var hood
var net: Node
var _streams := {}                    # tone -> AudioStreamWAV
var _playing := {}                    # car instance id -> AudioStreamPlayer3D
var _left := 0.0
## Stand-in cars of the tester (parts/selftest_sirens.gd); empty in play.
var test_cars: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	var dir: String = (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join(DIR)
	for tone: StringName in TONES:
		var wav := _load_wav(dir.path_join("%s.wav" % tone))
		if wav == null:
			hood.log_error("siren sound %s.wav is missing or not a mono 16 bit wav" % tone, MOD)
			continue
		_streams[tone] = wav


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	_refresh()


# ------------------------------------------------------------------ for the tester and later features

func stream_of(tone: StringName) -> AudioStreamWAV:
	return _streams.get(tone) as AudioStreamWAV


## The siren player of `car`, or null while it is silent.
func player_of(car: Variant) -> AudioStreamPlayer3D:
	if not is_instance_valid(car):
		return null
	var p: Variant = _playing.get((car as Object).get_instance_id())
	return p as AudioStreamPlayer3D if is_instance_valid(p) else null


func playing_count() -> int:
	return _playing.size()


## Which siren a car plays. One switch today, so every car wails; a later choice of tone goes in here.
func tone_of(_car: Node3D) -> StringName:
	return DEFAULT_TONE


## Where this player hears from: the camera, else their body.
func ear() -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		return cam.global_position
	var me: Node3D = _local_player()
	return me.global_position if me != null else Vector3.ZERO


# ------------------------------------------------------------------ the cars

func _refresh() -> void:
	var want: Array = _wanted_cars()
	var ids := {}
	for car: Node3D in want:
		ids[car.get_instance_id()] = true
	for id: int in _playing.keys():
		if not ids.has(id):
			_stop(id)
	for car: Node3D in want:
		_play(car)


## The cars that should be heard now: switch on, in range, the nearest MAX_PLAYING.
func _wanted_cars() -> Array:
	if net == null or not net.active or _streams.is_empty() or not is_inside_tree():
		return []
	var from := ear()
	var rows: Array = []
	var cars: Array = []
	cars.append_array(get_tree().get_nodes_in_group(&"vehicle"))
	cars.append_array(test_cars)
	for car: Variant in cars:
		if not _siren_on(car):
			continue
		var body: Node3D = car
		var dist: float = body.global_position.distance_to(from)
		if dist > RANGE:
			continue
		if _playing.has(body.get_instance_id()):
			dist -= KEEP_BONUS
		rows.append([dist, body])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for row: Array in rows.slice(0, MAX_PLAYING):
		out.append(row[1])
	return out


func _siren_on(car: Variant) -> bool:
	if not is_instance_valid(car) or not car is Node3D:
		return false
	var body: Node3D = car
	if not body.is_inside_tree() or body.is_queued_for_deletion():
		return false
	var on: Variant = body.get(&"net_siren")
	if not on is bool or not on:
		return false
	if not body.has_method(&"has_siren") or not bool(body.call(&"has_siren")):
		return false
	return not (body.has_method(&"is_wrecked") and bool(body.call(&"is_wrecked")))


func _play(car: Node3D) -> void:
	var id := car.get_instance_id()
	var p: AudioStreamPlayer3D = player_of(car)
	var tone := stream_of(tone_of(car))
	if tone == null:
		tone = _streams.values()[0]
	if p == null:
		# a fade of the last one may still run: never two on one car
		var old: Node = car.get_node_or_null(NodePath(NODE_NAME))
		if old != null:
			car.remove_child(old)
			old.queue_free()
		p = AudioStreamPlayer3D.new()
		p.name = NODE_NAME
		p.unit_size = UNIT_SIZE
		p.max_distance = RANGE
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = FAR_CUTOFF_HZ
		p.attenuation_filter_db = FAR_FILTER_DB
		p.volume_db = VOLUME_DB
		# no two sirens quite alike, or two cars together sound like one with an echo
		p.pitch_scale = 0.985 + 0.03 * float(absi(hash(id)) % 1000) / 999.0
		var cabin: Variant = car.get(&"cabin_offset")
		p.position = (cabin if cabin is Vector3 else Vector3.UP) + ROOF
		car.add_child(p)
		_playing[id] = p
	_place_ear(car, p)
	if p.stream != tone:
		p.stream = tone
		p.play(randf() * tone.get_length())
	elif not p.playing:
		p.play()


## In the car or out of it.
func _place_ear(car: Node3D, p: AudioStreamPlayer3D) -> void:
	var me: Node3D = _local_player()
	var peer: int = int(me.get(&"peer_id")) if me != null else 0
	var inside: bool = peer > 0 and car.has_method(&"is_occupant") and bool(car.call(&"is_occupant", peer))
	var bus: StringName = CABIN_BUS if inside and _ensure_cabin_bus() else SFX_BUS
	if p.bus != bus:
		p.bus = bus
	p.max_db = CABIN_MAX_DB if inside else MAX_DB


func _stop(id: int) -> void:
	var held: Variant = _playing.get(id)
	_playing.erase(id)
	if not is_instance_valid(held):
		return   # it went with its car
	var p: AudioStreamPlayer3D = held
	if not p.is_inside_tree():
		p.queue_free()
		return
	var fade := p.create_tween()
	fade.tween_property(p, ^"max_db", -24.0, FADE)   # max_db stops at -24; volume takes it the rest of the way
	fade.parallel().tween_property(p, ^"volume_db", -60.0, FADE)
	fade.tween_callback(p.queue_free)


func _local_player() -> Node3D:
	var me: Variant = UIManager.local_player if UIManager != null else null
	return me as Node3D if is_instance_valid(me) else null


# ------------------------------------------------------------------ sound files and the bus

## The low passed bus for who sits in the car, at the end of the layout (a bus sends only to one before it).
func _ensure_cabin_bus() -> bool:
	if AudioServer.get_bus_index(CABIN_BUS) >= 0:
		return true
	if AudioServer.get_bus_index(SFX_BUS) < 0:
		return false
	var idx := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(idx, CABIN_BUS)
	AudioServer.set_bus_send(idx, SFX_BUS)
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = CABIN_CUTOFF_HZ
	AudioServer.add_bus_effect(idx, low)
	return true


## A mono 16 bit wav of the mod folder as an endless loop (read as bytes: mods have no import step).
static func _load_wav(path: String) -> AudioStreamWAV:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" \
			or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var rate := 0
	var at := 12
	while at + 8 <= bytes.size():
		var kind := bytes.slice(at, at + 4).get_string_from_ascii()
		var size := bytes.decode_u32(at + 4)
		at += 8
		if at + size > bytes.size():
			return null
		if kind == "fmt ":
			if size < 16 or bytes.decode_u16(at) != 1 or bytes.decode_u16(at + 2) != 1 or bytes.decode_u16(at + 14) != 16:
				return null
			rate = bytes.decode_u32(at + 4)
		elif kind == "data" and rate > 0 and size >= 2:
			var wav := AudioStreamWAV.new()
			wav.format = AudioStreamWAV.FORMAT_16_BITS
			wav.mix_rate = rate
			wav.stereo = false
			wav.data = bytes.slice(at, at + size)
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = size >> 1
			return wav
		at += size + (size & 1)
	return null
