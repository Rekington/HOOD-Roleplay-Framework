extends Node
## The Herald's city photos on this client (server switch `herald_photos`; server hood_rp_server modules/herald_photos.gd,
## design docs/research/herald_photos.md, docs/herald_photos.md). MIT License, Copyright (c) 2026 Rekington.
##
## Every photo of an edition is made here, by this client, from a fixed camera the server names: a second view of the
## same world (the game's world lives in boot.gd's SubViewport with its own World3D, as the game's own HeistMapView
## shares it), one Camera3D at the spot, rendered for one frame. So every reader makes the same picture:
##   - the city only: for the one frame of the shot every player, NPC, car, dropped or placed thing, the world's run time
##     additions, the rain and our own marks are moved to the hidden layer (HIDDEN_BIT), which the photo camera leaves
##     out, and cast no shadow (the engine draws a shadow per light, not per camera, so a body left out of the shot would
##     still throw its shadow into it: N47). Insides of buildings and first person things are left out too. The main
##     view is held on its last picture for that one frame, so nobody sees anything blink. Decision 40: walkers and
##     traffic are hidden too.
##   - the light: the camera waits until this client's own clock is at the photo's hour (shot_hour: inside the band the
##     server picked, from the seed), as a photographer waits for the light. A band comes round every 12 real minutes.
##   - the weather: its own copy of the world's Environment, today's weather taken off and the photo's put on; the rain
##     is drawn by the grain pass from the seed.
##   - the 1989 look (develop): grey, levels, a press curve, rain, edge darkening, grain from the seed, a 45 degree
##     halftone screen of 3 px cells, ink 0.1 on the paper colour. Pure and seeded: the same shot gives the same pixels.
##   - a shot that is not a picture (one tone, no edges: the camera in a wall, a part of the city not drawn) is thrown
##     away and the slot keeps its drawn art (Decision 42: the plate until the photo is made).
## Cost: at most one shot every `pace` s (2), none while a frame's process time is over 20 ms or the paper was opened in
## the last 1.5 s, at most 8 an edition. The camera's view is freed after each shot. The developing runs on a worker
## thread. Kept on disk as grey PNGs in user://herald_photos/<n>_<date>/<id>.png, the last CACHE_KEEP editions.
##
## For the sheet: photo_texture(n, id) -> Texture2D or null; signal photo_ready(n, id, texture); and when the newspaper
## view (Engine meta hood_rp_newspaper) has put_photo(photo_id: String, texture: Texture2D), it is called with each photo
## of the edition it shows as soon as it is made. Nothing else of the sheet is touched here.
##
## Staff: /herald spot add asks this client for its camera (herald_spot_aim -> herald_spot_pose); /herald spot test
## shows the shot at once, in today's light, in a window. A press camera client (Decision 41) gets herald_photo_job and
## sends each photo as a grey PNG 480 wide (herald_photo_put).
## A player may turn photos off (set_photos_off, kept in user://): the slots then keep their drawn art.
## Does nothing with the switch off, on a server that isn't ours, or without photos in an edition.
##
## Game pieces used: WorldRuntime.current (get_world_3d, world_environment, players_root, props_root, local_fx),
## Weather (_base, _rain_node), GameState.time_of_day, UIManager.local_player, Performance, WorkerThreadPool,
## RenderingServer.frame_post_draw. Layers as the game names them: 1 world, 11 to 18 insides, 19 first person, 20 map.

signal photo_ready(n: int, id: String, texture: Texture2D)

const FEATURE := "herald_photos"
const META := &"hood_rp_herald_camera"
const NEWS_META := &"hood_rp_newspaper"
const TEST_WINDOW := &"hood_rp_photo_test"
const SETTINGS := "user://hood_rp_herald_photos.cfg"
const CACHE_DIR := "user://herald_photos"
const CACHE_KEEP := 14
## Layer 10 is not used by the game (layer names in its project: 1, 11 to 19, 20 is the map gizmo).
const HIDDEN_BIT := 1 << 9
const FP_MASK := 1 << 18
const INTERIOR_MASK := ((1 << 8) - 1) << 10
const GIZMO_BIT := 1 << 19
const PHOTO_MASK := 0xFFFFF & ~HIDDEN_BIT & ~FP_MASK & ~INTERIOR_MASK & ~GIZMO_BIT
## What is hidden in a shot: these groups, plus the world's own run time holders (hidden_visuals).
const HIDE_GROUPS: Array[StringName] = [&"player", &"local_player", &"npc", &"vehicle", &"placed_prop", &"carryable",
	&"projectile", &"ping_marker", &"hood_rp_photo_hidden"]
const SCALE := 1.5
const MAX_SIZE := Vector2i(964, 549)
const PER_EDITION := 8
const PACE := 2.0
const FRAME_MS := 20.0
const OPEN_QUIET_MS := 1500
const LOOK_EVERY := 0.5
const SHOT_SLACK := 0.5          # game hours either side of the shot hour (15 real seconds)
## The same bands as hood_rp_server data/herald_photo_spots.gd (shot_hour is the same function there).
const BANDS := ["morning", "day", "evening", "night"]
const BAND_HOURS := {"morning": [6.0, 11.0], "day": [11.0, 17.0], "evening": [17.0, 21.0], "night": [21.0, 30.0]}
const BAND_EDGE := 0.5
# the look
const CELL := 4.5                # 3 px at the slot's size: the picture is made 1.5 times as big
const PAPER := Color(0.87, 0.85, 0.78)
const INK := 0.1
const ONE_TONE := 0.9            # more than this share of the picture in one sixteenth of the tones: not a picture
const EDGES_MIN := 1.5           # mean step between neighbours (0 to 255) under this: not a picture
const PNG_WIDTH := 480
const PNG_MAX := 60000

var hood
var net: Node
var _off := false
var _jobs := {}              # "<n>:<id>" -> {n, date, id, band, weather, seed, slot, cam, state, upload}
var _textures := {}          # "<n>:<id>" -> ImageTexture
var _made := {}              # n -> shots made this session
var _pace := PACE
var _last_shot := -100000
var _busy := false
var _look_in := 0.0
var _paper_open := false
var _paper_changed := -100000
var _test_tex: Texture2D
var _test_rect: TextureRect
var _test_label: Control


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		_off = bool(cfg.get_value("photos", "off", false))
	net.on("herald_paper", on_paper)
	net.on("herald_photo_cams", _on_cams)
	net.on("herald_photo_job", _on_job)
	net.on("herald_photo_test", _on_test)
	net.on("herald_spot_aim", _on_aim)
	net.on("herald_photo_put", func(d: Variant) -> void:
		if d is Dictionary and not bool((d as Dictionary).get("ok", false)):
			print("hood_rp: herald photo %s not stored: %s" % [d.get("id", ""), d.get("why", "")]))
	hood.ui.window(TEST_WINDOW, "Test shot", _build_test, {"width": 1000})
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_jobs.clear()
			_made.clear())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


## A player's own choice: no photos, the drawn art stays. Kept in user://.
func set_photos_off(off: bool) -> void:
	_off = off
	var cfg := ConfigFile.new()
	cfg.set_value("photos", "off", off)
	cfg.save(SETTINGS)


func photos_off() -> bool:
	return _off


## The photo of edition n, null until it is made.
func photo_texture(n: int, id: String) -> Texture2D:
	return _textures.get("%d:%s" % [n, id])


# ------------------------------------------------------------------ what to make

## herald_paper: an edition with photos was opened. Cached ones come at once, the rest are waited for.
func on_paper(data: Variant) -> void:
	if not is_on() or _off or not data is Dictionary:
		return
	var edition: Variant = (data as Dictionary).get("edition")
	if not edition is Dictionary or not (edition as Dictionary).get("photos") is Array or bool(edition.get("weekly", false)):
		return
	var n := int(edition.get("n", 0))
	var date := String(edition.get("date", ""))
	var need_cams := false
	for photo: Variant in edition["photos"]:
		if not photo is Dictionary:
			continue
		var key := _add_job(n, date, photo, false)
		if key == "":
			continue
		var job: Dictionary = _jobs[key]
		if String(job["state"]) == "wait" and not _from_cache(job):
			need_cams = need_cams or job["cam"] == null
		elif _textures.has(key):
			_deliver(n, String(job["id"]), _textures[key])
	if need_cams:
		net.request("herald_photo_cams", {"n": n})


func _add_job(n: int, date: String, photo: Dictionary, upload: bool) -> String:
	var id := String(photo.get("id", "")) if photo.get("id") is String else ""
	var slot: Variant = photo.get("slot")
	if n <= 0 or id == "" or not slot is Array or (slot as Array).size() != 2:
		return ""
	var key := "%d:%s" % [n, id]
	if not _jobs.has(key):
		_jobs[key] = {"n": n, "date": date, "id": id, "band": String(photo.get("band", "day")),
			"weather": String(photo.get("weather", "clear")), "seed": int(photo.get("seed", 0)),
			"slot": [float(slot[0]), float(slot[1])], "cam": null, "state": "wait", "upload": upload}
	if upload:
		_jobs[key]["upload"] = true
	return key


func _on_cams(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("cams") is Dictionary:
		return
	var d: Dictionary = data
	_pace = clampf(float(d.get("pace", PACE)), PACE, 30.0)
	var n := int(d.get("n", 0))
	for id: Variant in d["cams"]:
		var key := "%d:%s" % [n, String(id)]
		if _jobs.has(key) and d["cams"][id] is Dictionary:
			_jobs[key]["cam"] = d["cams"][id]


## A press camera: make these and send them (Decision 41).
func _on_job(data: Variant) -> void:
	if not is_on() or not data is Dictionary or not (data as Dictionary).get("photos") is Array:
		return
	var d: Dictionary = data
	_pace = clampf(float(d.get("pace", PACE)), PACE, 30.0)
	for photo: Variant in d["photos"]:
		if not photo is Dictionary:
			continue
		var key := _add_job(int(d.get("n", 0)), String(d.get("date", "")), photo, true)
		if key == "":
			continue
		_jobs[key]["cam"] = {"pos": photo.get("pos"), "rot": photo.get("rot"), "fov": photo.get("fov", 50.0),
			"far": photo.get("far", 60.0)}
		if String(_jobs[key]["state"]) == "done":
			_upload(_jobs[key])   # made already as a reader: send what is kept


# ------------------------------------------------------------------ when

func _process(delta: float) -> void:
	var view: Object = Engine.get_meta(NEWS_META) if Engine.has_meta(NEWS_META) else null
	var open: bool = view != null and is_instance_valid(view) and view.has_method(&"is_open") and bool(view.call(&"is_open"))
	if open != _paper_open:
		_paper_open = open
		_paper_changed = Time.get_ticks_msec()
	_look_in -= delta
	if _look_in > 0.0 or _busy or _jobs.is_empty():
		return
	_look_in = LOOK_EVERY
	if not is_on() or _off:
		return
	var why := may_shoot(Time.get_ticks_msec(), _last_shot, _pace,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Time.get_ticks_msec() - _paper_changed < OPEN_QUIET_MS)
	if why != "":
		return
	var hour := GameState.time_of_day * 24.0
	for key: String in _jobs:
		var job: Dictionary = _jobs[key]
		if String(job["state"]) != "wait" or job["cam"] == null or int(_made.get(job["n"], 0)) >= PER_EDITION:
			continue
		if in_light(String(job["band"]), int(job["seed"]), hour):
			_shoot(job)
			return


## "" when a shot may be taken now, else why not.
static func may_shoot(now_ms: int, last_ms: int, pace: float, frame_ms: float, opening: bool) -> String:
	if now_ms - last_ms < int(maxf(PACE, pace) * 1000.0):
		return "pace"
	if frame_ms > FRAME_MS:
		return "busy frame"
	if opening:
		return "opening"
	return ""


## The game hour a photo of that band and seed is taken at (the same as the server's data/herald_photo_spots.gd).
static func shot_hour(band: String, seed: int) -> float:
	var span: Array = BAND_HOURS.get(band, BAND_HOURS["day"])
	var from := float(span[0]) + BAND_EDGE
	var room := float(span[1]) - float(span[0]) - 2.0 * BAND_EDGE
	return fposmod(from + room * float(posmod(seed, 1000)) / 1000.0, 24.0)


## Is this client's clock at the photo's light now?
static func in_light(band: String, seed: int, hour: float) -> bool:
	return absf(wrapf(hour - shot_hour(band, seed), -12.0, 12.0)) <= SHOT_SLACK


# ------------------------------------------------------------------ the shot

func _shoot(job: Dictionary) -> void:
	_busy = true
	_last_shot = Time.get_ticks_msec()
	_made[job["n"]] = int(_made.get(job["n"], 0)) + 1
	var size := shot_size(job["slot"])
	var image: Image = await render(job["cam"], String(job["weather"]), size)
	var out := {}
	if image != null:
		out = await develop_async(image, int(job["seed"]), String(job["weather"]), bool(job["upload"]), job["slot"])
	if out.is_empty() or not bool(out.get("ok", false)):
		job["state"] = "failed"   # the slot keeps its drawn art
		_busy = false
		return
	job["state"] = "done"
	var ink: Image = out["ink"]
	_save(job, ink)
	var tex := ImageTexture.create_from_image(out["rgb"])
	_textures["%d:%s" % [job["n"], job["id"]]] = tex
	_deliver(int(job["n"]), String(job["id"]), tex)
	if bool(job["upload"]) and out.get("png") is PackedByteArray:
		net.request("herald_photo_put", {"n": job["n"], "id": job["id"], "png": out["png"]})
	_busy = false


## The picture size: the slot's shape at 1.5 times, at most 964 by 549.
static func shot_size(slot: Array) -> Vector2i:
	var w := maxf(1.0, float(slot[0]))
	var h := maxf(1.0, float(slot[1]))
	var s := minf(SCALE, minf(float(MAX_SIZE.x) / w, float(MAX_SIZE.y) / h))
	return Vector2i(maxi(8, roundi(w * s)), maxi(8, roundi(h * s)))


## One frame of the city from the camera, with everything run time left out. null when there is no world to draw.
func render(cam: Variant, weather: String, size: Vector2i) -> Image:
	var world: Node = WorldRuntime.current
	if DisplayServer.get_name() == "headless" or world == null or not is_instance_valid(world) or not world.is_inside_tree() \
			or not cam is Dictionary:
		return null
	var pos := _vec((cam as Dictionary).get("pos"))
	var rot := _vec((cam as Dictionary).get("rot"))
	if pos == Vector3.INF or rot == Vector3.INF:
		return null
	var view := SubViewport.new()
	view.name = "HeraldPhotoView"
	view.size = size
	view.world_3d = (world as Node3D).get_world_3d()
	view.transparent_bg = false
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.audio_listener_enable_3d = false
	view.handle_input_locally = false
	view.positional_shadow_atlas_size = 1024
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera := Camera3D.new()
	camera.name = "HeraldPhotoCamera"
	camera.fov = clampf(float((cam as Dictionary).get("fov", 50.0)), 35.0, 60.0)
	camera.near = 0.2
	camera.far = clampf(float((cam as Dictionary).get("far", 60.0)), 30.0, 90.0)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.cull_mask = PHOTO_MASK
	camera.environment = photo_environment(world, weather)
	camera.position = pos
	camera.rotation_degrees = rot
	camera.current = true
	view.add_child(camera)
	add_child(view)
	await get_tree().process_frame
	if not is_instance_valid(world):
		view.queue_free()
		return null
	var held := hide_for_shot(hidden_visuals(world))
	var main: Viewport = world.get_viewport()
	var main_mode := -1
	if main is SubViewport and (main as SubViewport).render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		main_mode = SubViewport.UPDATE_ALWAYS
		(main as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED   # its last picture stays up
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image: Image = view.get_texture().get_image() if view.get_texture() != null else null
	unhide(held)
	if main_mode >= 0 and is_instance_valid(main) and (main as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED:
		(main as SubViewport).render_target_update_mode = main_mode
	view.queue_free()
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
	return image


## The world's Environment for this photo: today's weather taken off (the base values the game's Weather keeps), the
## photo's own fog and light put on.
func photo_environment(world: Node, weather: String) -> Environment:
	var holder: Variant = world.get(&"world_environment")
	var src: Environment = (holder as WorldEnvironment).environment if holder is WorldEnvironment else null
	var env: Environment = src.duplicate() as Environment if src != null else Environment.new()
	var wx: Node = get_node_or_null(^"/root/Weather")
	var base: Variant = wx.get(&"_base") if wx != null else null
	if base is Dictionary:
		for key: StringName in [&"fog_enabled", &"fog_density", &"fog_depth_begin", &"fog_depth_end", &"fog_light_color",
				&"fog_light_energy", &"fog_sky_affect"]:
			if (base as Dictionary).has(key):
				env.set(key, base[key])
	match weather:
		"fog", "rain":
			env.fog_enabled = true
			if env.fog_mode == Environment.FOG_MODE_EXPONENTIAL:
				env.fog_density += 0.009 if weather == "fog" else 0.006
			else:
				env.fog_depth_end = maxf(40.0, env.fog_depth_end * (0.45 if weather == "fog" else 0.75))
				env.fog_depth_begin = minf(env.fog_depth_begin, env.fog_depth_end * 0.6)
			env.tonemap_exposure *= 0.9
		"cloud":
			env.tonemap_exposure *= 0.85
	return env


## Every drawn thing a photo must not show: the groups of HIDE_GROUPS, the world's players, props and local effects,
## whatever was added to the world at run time (no owner), and the game's rain. `world` may be null (only the groups).
func hidden_visuals(world: Node) -> Array:
	var roots: Array = []
	for group: StringName in HIDE_GROUPS:
		roots.append_array(get_tree().get_nodes_in_group(group))
	if world != null and is_instance_valid(world):
		for prop: StringName in [&"players_root", &"props_root", &"local_fx"]:
			var holder: Variant = world.get(prop)
			if holder is Node:
				roots.append(holder)
		for child: Node in world.get_children():
			if child is Node3D and child.owner == null:
				roots.append(child)
	var wx: Node = get_node_or_null(^"/root/Weather")
	var rain: Variant = wx.get(&"_rain_node") if wx != null else null
	if rain is Node and is_instance_valid(rain):
		roots.append(rain)
	var seen := {}
	var out: Array = []
	for root: Variant in roots:
		if not root is Node or not is_instance_valid(root):
			continue
		var found: Array = (root as Node).find_children("*", "VisualInstance3D", true, false)
		if root is VisualInstance3D:
			found.append(root)
		for v: Node in found:
			var id := v.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				out.append(v)
	return out


## For one frame: each on the hidden layer only, no shadow, a light dark. Returns what to give back.
static func hide_for_shot(visuals: Array) -> Array:
	var held: Array = []
	for v: Variant in visuals:
		if not is_instance_valid(v) or not v is VisualInstance3D:
			continue
		var vi: VisualInstance3D = v
		var row: Array = [vi, vi.layers, null, null]   # [node, layers, its shadow setting, a light's visible]
		vi.layers = HIDDEN_BIT
		if vi is GeometryInstance3D:
			row[2] = (vi as GeometryInstance3D).cast_shadow
			(vi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vi is Light3D:
			row[3] = vi.visible
			vi.visible = false
		held.append(row)
	return held


static func unhide(held: Array) -> void:
	for row: Array in held:
		if not is_instance_valid(row[0]):
			continue
		var vi: VisualInstance3D = row[0]
		vi.layers = int(row[1])
		if row[2] != null and vi is GeometryInstance3D:
			(vi as GeometryInstance3D).cast_shadow = row[2]
		if row[3] is bool:
			vi.visible = bool(row[3])


# ------------------------------------------------------------------ the 1989 look (pure, seeded, on a worker thread)

func develop_async(image: Image, seed: int, weather: String, png: bool, slot: Array) -> Dictionary:
	var box := {"rgba": image.get_data(), "w": image.get_width(), "h": image.get_height(), "seed": seed, "weather": weather,
		"png": png, "slot": slot}
	var task := WorkerThreadPool.add_task(_develop_task.bind(box), false, "herald photo")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if not bool(box.get("ok", false)):
		return {"ok": false, "why": box.get("why", "")}
	var out := {"ok": true, "ink": Image.create_from_data(box["w"], box["h"], false, Image.FORMAT_L8, box["ink"]),
		"rgb": Image.create_from_data(box["w"], box["h"], false, Image.FORMAT_RGB8, box["rgb"])}
	if box.get("png") is PackedByteArray:
		out["png"] = box["png"]
	return out


## On a worker thread: only `box` and static functions.
func _develop_task(box: Dictionary) -> void:
	var made := develop(box["rgba"], int(box["w"]), int(box["h"]), int(box["seed"]), String(box["weather"]))
	box["ok"] = made["ok"]
	box["why"] = made.get("why", "")
	if not bool(made["ok"]):
		return
	box["ink"] = made["ink"]
	box["rgb"] = colour(made["ink"])
	if bool(box["png"]):
		box["png"] = press_png(made["ink"], int(box["w"]), int(box["h"]), box["slot"])


## RGBA8 bytes of a shot -> {ok, ink: PackedByteArray (L8, 255 paper, 0 ink), why}. The same input and seed always
## give the same bytes.
static func develop(rgba: PackedByteArray, w: int, h: int, seed: int, weather: String) -> Dictionary:
	var count := w * h
	if count <= 0 or rgba.size() < count * 4:
		return {"ok": false, "why": "no picture"}
	var lum := PackedFloat32Array()
	lum.resize(count)
	var bins := PackedInt32Array()
	bins.resize(256)
	for i in count:
		var l := 0.2126 * rgba[i * 4] + 0.7152 * rgba[i * 4 + 1] + 0.0722 * rgba[i * 4 + 2]
		lum[i] = l
		bins[clampi(int(l), 0, 255)] += 1
	# a picture or not: one tone, or no edges
	var most := 0
	for b in 16:
		var sum := 0
		for k in 16:
			sum += bins[b * 16 + k]
		most = maxi(most, sum)
	if float(most) > ONE_TONE * count:
		return {"ok": false, "why": "one tone"}
	var steps := 0.0
	var looked := 0
	for y in range(0, h - 1, 2):
		for x in range(0, w - 1, 2):
			var i := y * w + x
			steps += absf(lum[i] - lum[i + 1]) + absf(lum[i] - lum[i + w])
			looked += 2
	if looked == 0 or steps / looked < EDGES_MIN:
		return {"ok": false, "why": "no edges"}
	# levels from the 2nd to the 98th hundredth
	var lo := _percentile(bins, count, 0.02)
	var hi := _percentile(bins, count, 0.98)
	var span := maxf(8.0, hi - lo)
	var tone := PackedFloat32Array()
	tone.resize(count)
	var cx := w * 0.5
	var cy := h * 0.5
	for y in h:
		for x in w:
			var i := y * w + x
			var t := clampf((lum[i] - lo) / span, 0.0, 1.0)
			if weather == "fog":
				t = 0.3 + 0.7 * t          # fog lifts the blacks
			elif weather == "rain":
				t = 0.12 + 0.88 * t
			t = clampf((t * t * (3.0 - 2.0 * t) * 0.6 + t * 0.4 - 0.04) / 0.92, 0.0, 1.0)   # the press curve
			var dx := (x - cx) / cx
			var dy := (y - cy) / cy
			t *= 1.0 - 0.22 * (dx * dx + dy * dy) * 0.5   # the edges darken a little
			t += (_noise(x, y, seed) - 0.5) * 0.08        # grain
			tone[i] = clampf(t, 0.0, 1.0)
	if weather == "rain":
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		for s in maxi(20, count / 4000):
			var x0 := rng.randf() * w
			var y0 := rng.randf() * h
			var length := rng.randi_range(10, 30)
			for k in length:
				var px := int(x0 + k * 0.3)
				var py := int(y0 + k)
				if px >= 0 and px < w and py >= 0 and py < h:
					tone[py * w + px] = minf(1.0, tone[py * w + px] + 0.35)
	# the halftone screen at 45 degrees
	var ink := PackedByteArray()
	ink.resize(count)
	var half := CELL * 0.5
	for y in h:
		for x in w:
			var i := y * w + x
			var u := fposmod((x + y) * 0.70710678, CELL) - half
			var v := fposmod((x - y) * 0.70710678, CELL) - half
			var radius := sqrt(1.0 - tone[i]) * CELL * 0.70710678
			var cover := clampf(radius - sqrt(u * u + v * v) + 0.5, 0.0, 1.0)
			ink[i] = 255 - int(round(cover * 255.0))
	return {"ok": true, "ink": ink}


static func _percentile(bins: PackedInt32Array, count: int, share: float) -> float:
	var want := int(count * share)
	var sum := 0
	for b in 256:
		sum += bins[b]
		if sum > want:
			return float(b)
	return 255.0


## 0 to 1, the same for the same x, y and seed on every machine.
static func _noise(x: int, y: int, seed: int) -> float:
	var n := x * 374761393 + y * 668265263 + seed * 69069
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


## The ink map in the sheet's ink on the paper colour, RGB8.
static func colour(ink: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(ink.size() * 3)
	var paper := [int(PAPER.r * 255.0), int(PAPER.g * 255.0), int(PAPER.b * 255.0)]
	var dark := int(INK * 255.0)
	for i in ink.size():
		var t := ink[i] / 255.0
		for c in 3:
			out[i * 3 + c] = int(dark + (int(paper[c]) - dark) * t)
	return out


## The Discord image: grey, PNG_WIDTH wide, the slot's shape, under PNG_MAX bytes (fewer greys when it is not).
static func press_png(ink: PackedByteArray, w: int, h: int, slot: Array) -> PackedByteArray:
	var image := Image.create_from_data(w, h, false, Image.FORMAT_L8, ink)
	var height := roundi(PNG_WIDTH * float(slot[1]) / maxf(1.0, float(slot[0])))
	image.resize(PNG_WIDTH, height, Image.INTERPOLATE_BILINEAR)
	var data := image.get_data()
	var paper_l := 0.2126 * PAPER.r + 0.7152 * PAPER.g + 0.0722 * PAPER.b
	for step: int in [1, 16, 32]:
		var grey := PackedByteArray()
		grey.resize(data.size())
		for i in data.size():
			var g := int((INK + (paper_l - INK) * data[i] / 255.0) * 255.0)
			grey[i] = (g / step) * step
		var png := Image.create_from_data(PNG_WIDTH, height, false, Image.FORMAT_L8, grey).save_png_to_buffer()
		if png.size() <= PNG_MAX:
			return png
	return PackedByteArray()


# ------------------------------------------------------------------ the cache

func _dir_of(job: Dictionary) -> String:
	return CACHE_DIR.path_join("%d_%s" % [int(job["n"]), String(job["date"]).replace("/", "")])


func _save(job: Dictionary, ink: Image) -> void:
	var dir := _dir_of(job)
	DirAccess.make_dir_recursive_absolute(dir)
	ink.save_png(dir.path_join(String(job["id"]) + ".png"))
	_prune()


## A photo made before: loaded, coloured on a worker thread and handed over. True when it is there.
func _from_cache(job: Dictionary) -> bool:
	var path := _dir_of(job).path_join(String(job["id"]) + ".png")
	if not FileAccess.file_exists(path):
		return false
	var image := Image.load_from_file(path)
	if image == null or image.get_format() != Image.FORMAT_L8:
		return false
	job["state"] = "done"
	_load_cached(job, image)
	return true


func _load_cached(job: Dictionary, image: Image) -> void:
	var box := {"ink": image.get_data()}
	var task := WorkerThreadPool.add_task(_colour_task.bind(box), false, "herald photo")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var tex := ImageTexture.create_from_image(Image.create_from_data(image.get_width(), image.get_height(), false,
		Image.FORMAT_RGB8, box["rgb"]))
	_textures["%d:%s" % [job["n"], job["id"]]] = tex
	_deliver(int(job["n"]), String(job["id"]), tex)
	if bool(job["upload"]):
		_upload(job)


## On a worker thread.
func _colour_task(box: Dictionary) -> void:
	box["rgb"] = colour(box["ink"])


## A press camera sends a photo it has kept (made as a reader before the job came).
func _upload(job: Dictionary) -> void:
	var path := _dir_of(job).path_join(String(job["id"]) + ".png")
	var image: Image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if image == null:
		return
	var png := press_png(image.get_data(), image.get_width(), image.get_height(), job["slot"])
	if not png.is_empty():
		net.request("herald_photo_put", {"n": job["n"], "id": job["id"], "png": png})


## The last CACHE_KEEP editions stay on disk.
func _prune() -> void:
	var dirs := Array(DirAccess.get_directories_at(CACHE_DIR))
	if dirs.size() <= CACHE_KEEP:
		return
	dirs.sort_custom(func(a: String, b: String) -> bool:
		var da := a.get_slice("_", 1)
		var db := b.get_slice("_", 1)
		return da < db if da != db else int(a.get_slice("_", 0)) < int(b.get_slice("_", 0)))
	for dir: String in dirs.slice(0, dirs.size() - CACHE_KEEP):
		var path := CACHE_DIR.path_join(dir)
		for f: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(f))
		DirAccess.remove_absolute(path)


# ------------------------------------------------------------------ to the sheet

func _deliver(n: int, id: String, tex: Texture2D) -> void:
	photo_ready.emit(n, id, tex)
	if not Engine.has_meta(NEWS_META):
		return
	var view: Object = Engine.get_meta(NEWS_META)
	if view == null or not is_instance_valid(view) or not view.has_method(&"put_photo"):
		return
	var shown: Variant = view.get(&"_edition")
	if shown is Dictionary and int((shown as Dictionary).get("n", n)) != n:
		return   # another edition is in the hands; it gets its photo when it is opened
	view.call(&"put_photo", id, tex)


# ------------------------------------------------------------------ staff

## /herald spot add: where this player stands and looks.
func _on_aim(data: Variant) -> void:
	if not data is Dictionary or not is_on():
		return
	var cam: Camera3D = net.camera()
	if cam == null or not is_instance_valid(cam):
		return
	var p := cam.global_position
	var r := cam.global_rotation_degrees
	net.request("herald_spot_pose", {"token": (data as Dictionary).get("token"), "pos": [p.x, p.y, p.z], "rot": [r.x, r.y, r.z],
		"fov": cam.fov})


## /herald spot test: the shot at once, in today's light, shown full size.
func _on_test(data: Variant) -> void:
	if not data is Dictionary or not is_on() or _busy:
		return
	var d: Dictionary = data
	var slot: Array = d.get("slot", [642.7, 228.0]) if d.get("slot") is Array else [642.7, 228.0]
	_busy = true
	var image: Image = await render(d, String(d.get("weather", "clear")), shot_size(slot))
	var out := {}
	if image != null:
		out = await develop_async(image, int(d.get("seed", 0)), String(d.get("weather", "clear")), false, slot)
	_busy = false
	if out.is_empty() or not bool(out.get("ok", false)):
		hood.ui.toast("No picture from %s: %s." % [d.get("id", ""), "nothing drawn here" if out.is_empty() else out.get("why", "")], 3)
		return
	_test_tex = ImageTexture.create_from_image(out["rgb"])
	hood.ui.open(TEST_WINDOW)
	_show_test("%s, %s, %s" % [d.get("id", ""), d.get("band", ""), d.get("weather", "")])


func _build_test(box: VBoxContainer, _w: Node) -> void:
	_test_label = hood.ui.text("", false)
	_test_label.name = "HeraldTestLine"
	box.add_child(_test_label)
	_test_rect = TextureRect.new()
	_test_rect.name = "HeraldTestShot"
	_test_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_test_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_test_rect.custom_minimum_size = Vector2(964, 342)
	box.add_child(_test_rect)
	box.add_child(hood.ui.button("Close", func() -> void: hood.ui.close(TEST_WINDOW)))
	if _test_tex != null:
		_show_test("")


func _show_test(line: String) -> void:
	if is_instance_valid(_test_rect):
		_test_rect.texture = _test_tex
		if _test_tex != null:
			_test_rect.custom_minimum_size = Vector2(_test_tex.get_width(), _test_tex.get_height())
	if is_instance_valid(_test_label) and line != "":
		_test_label.set(&"text", line)


static func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		for x: Variant in v:
			if not (x is float or x is int):
				return Vector3.INF
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.INF
