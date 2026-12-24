extends Node
## The Herald's city photos on this client (server switch `herald_photos`; server hood_rp_server modules/herald_photos.gd,
## docs/herald_photos.md). MIT License, Copyright (c) 2026 Rekington.
##
## The photos are taken in the living city by the server while nobody is on, never by a player's game. This part fetches the
## finished pictures and prints them:
##   - an edition's `photos` name the picture that stands in each slot (`shot`, "" for a drawing). One this game has not kept
##     is asked for (herald_photo_get) and comes once, whatever papers it is in (parts/photo_box.gd).
##   - it is cut to the slot's shape and printed (develop) on a worker thread: grey, the shadows of each part of the picture
##     lifted so people, cars and shop fronts stay readable by night too, a soft press curve, rain, dark edges, grain from
##     the seed, a 45 degree halftone screen, ink on the paper colour. Pure and seeded: the same photo, the same pixels.
##   - it is on the page as soon as it is there, and a better one that comes in later takes its place, with its caption.
##   - no picture, or none within WAIT_MS: a drawing of that kind of place (plate), and the caption says so.
##
## For the sheet: photo_texture(n, id) -> Texture2D or null; signal photo_ready(n, id, texture); and when the newspaper
## view (Engine meta hood_rp_newspaper) has put_photo(photo_id: String, texture: Texture2D), it is called with each photo
## of the edition it shows as soon as it is made. Nothing else of the sheet is touched here.
##
## Staff: /herald spot add asks this client for its camera (herald_spot_aim -> herald_spot_pose); /herald spot test
## shows what the camera frames, in a window: the empty city from this game (render), only to judge the spot. It is never
## printed in a paper.
## A player may turn photos off (set_photos_off, kept in user://): the slots then keep their drawn art.
## Does nothing with the switch off, on a server that isn't ours, or without photos in an edition.
##
## Game pieces used: WorldRuntime.current (get_world_3d, world_environment, players_root, props_root, local_fx, sun),
## Weather (_rain_node), the scenes of SCENES, UIManager.local_player, WorkerThreadPool, RenderingServer.frame_post_draw.
## Layers as the game names them: 1 world, 11 to 18 insides, 19 first person, 20 map.

signal photo_ready(n: int, id: String, texture: Texture2D)

const FEATURE := "herald_photos"
const META := &"hood_rp_herald_camera"
const NEWS_META := &"hood_rp_newspaper"
const TEST_WINDOW := &"hood_rp_photo_test"
const SETTINGS := "user://hood_rp_herald_photos.cfg"
const OLD_CACHE := "user://herald_photos"   # pictures of versions that took them here: thrown away
const BOX := &"hood_rp_photo_box"
const WAIT_MS := 20000           # then a drawing stands in until the picture is there
## Layer 10 is not used by the game (layer names in its project: 1, 11 to 19, 20 is the map gizmo).
const HIDDEN_BIT := 1 << 9
const FP_MASK := 1 << 18
const INTERIOR_MASK := ((1 << 8) - 1) << 10
const GIZMO_BIT := 1 << 19
const PHOTO_MASK := 0xFFFFF & ~HIDDEN_BIT & ~FP_MASK & ~INTERIOR_MASK & ~GIZMO_BIT
## What is hidden in a shot: these groups, plus the world's own run time holders (hidden_visuals).
const HIDE_GROUPS: Array[StringName] = [&"player", &"local_player", &"npc", &"vehicle", &"placed_prop", &"carryable",
	&"projectile", &"ping_marker", &"graffiti_spot", &"hood_rp_photo_hidden"]
const SCALE := 1.5
const MAX_SIZE := Vector2i(1280, 720)
const DEVELOP_MOST := 3          # pictures in the bath at once (worker threads)
const TEXTURES_KEPT := 40
const LOOK_EVERY := 0.1
## The picture's own light: [the sun's height in degrees, its strength, the sky's grey, the shade's strength].
const LIGHT := {"morning": [24.0, 1.25, 0.80, 0.50], "day": [54.0, 1.35, 0.88, 0.55], "evening": [15.0, 1.1, 0.62, 0.42],
	"night": [38.0, 0.5, 0.05, 0.14]}
const SUN_SIDE := 42.0           # degrees the light comes in from beside the camera
## What stands in front of the camera for a story about a thing: [[scene], metres right of the middle, metres nearer,
## turned, rolled over (degrees), metres up]. One scene of each list, by the seed.
const CARS := ["res://scenes/vehicles/sedan.tscn", "res://scenes/vehicles/hatchback.tscn", "res://scenes/vehicles/sedan2.tscn",
	"res://scenes/vehicles/basic_car.tscn"]
const BOXES := ["res://scenes/world/city/pieces/Props/Box01.tscn", "res://scenes/world/city/pieces/Props/Box02.tscn",
	"res://scenes/world/city/pieces/Props/Box03.tscn"]
const BAG := ["res://scenes/world/city/pieces/Props/TrashBag.tscn"]
const BIN := ["res://scenes/world/city/pieces/Props/TrashBin.tscn"]
const PALLET := ["res://scenes/world/city/pieces/Props/Pallet.tscn"]
const SCENES := {
	"car": [[CARS, 1.0, 0.0, 38.0, 0.0, 0.0]],
	"wreck": [[CARS, 0.8, 0.0, 62.0, 90.0, 0.0], [BIN, -2.6, 0.6, 20.0, 90.0, 0.0]],
	"goods": [[PALLET, 0.0, 1.0, 12.0, 0.0, 0.0], [BOXES, -0.4, 1.0, 20.0, 0.0, 0.16], [BOXES, 0.5, 1.2, -14.0, 0.0, 0.16],
		[BOXES, 1.7, 0.6, 40.0, 0.0, 0.0], [BOXES, -1.7, 1.4, 8.0, 0.0, 0.0]],
	"bags": [[BIN, -1.0, 0.4, 10.0, 0.0, 0.0], [BAG, 0.1, 1.0, 30.0, 0.0, 0.0], [BAG, 0.8, 0.7, 140.0, 0.0, 0.0],
		[BAG, 1.5, 1.2, 250.0, 0.0, 0.0], [BAG, 0.5, 1.6, 80.0, 0.0, 0.0]]}
const SET_NEAR := 5.0            # metres from the camera to the set
const SET_FAR := 8.0
# the look
const CELL := 4.5                # 3 px at the slot's size: the picture is made 1.5 times as big
const PAPER := Color(0.87, 0.85, 0.78)
const INK := 0.1
# is it a picture at all? Measured on its own range of tones, not on 0 to 255: a street in the dark has few of them and is one
const ONE_TONE := 0.9            # more than this share of the picture in one sixteenth of its tones: not a picture
const EDGES_MIN := 0.006         # mean step between neighbours under this share of its tones: not a picture (real ones 0.02 to 0.04)
const SPAN_MIN := 8.0            # fewer tones than this: not a picture
const TONE_MIDDLE := 0.55        # the tone each part of a picture is pulled towards (0 ink, 1 paper)
const TONE_PULL := 0.6           # how far: 0 not at all, 1 every part the same
const LIFT_LEAST := 0.22         # the most a dark part is lifted (the exponent of its tones)
const LIFT_MOST := 1.6
const TONE_STEPS := 32           # exponents in the table
# a dim picture (its lights at DIM_FROM or below, all of it at DIM_FULL) is lifted more, and what is small in it, people and doors,
# stands out more from what is behind it; a bright one stays as it is
const DIM_FROM := 150.0
const DIM_FULL := 90.0
const DIM_MIDDLE := 0.62
const DIM_PULL := 0.7
const DIM_DETAIL := 0.8
const DETAIL_PX := 20            # small: less than about this many pixels
const LOCAL := 0.25              # what stands out from its surroundings stands out more
const PART_PX := 48              # a part: this many pixels square
const GRAIN := 128
const PNG_WIDTH := 480
const PNG_MAX := 60000

var hood
var net: Node
var _off := false
var _jobs := {}              # "<n>:<id>" -> {n, id, shot, slot, band, weather, seed, place, state ("wait", "bath", "done"), shown: the
                             # shot that is on the page, "plate" for a drawing, "" for nothing yet, since: msec}
var _textures := {}          # "<n>:<id>" -> ImageTexture
var _bath := 0               # pictures being developed
var _why := ""               # why the last render gave nothing
var _busy := false
var _look_in := 0.0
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
	net.on("herald_photo_list", _on_list)
	net.on("herald_photo_test", _on_test)
	net.on("herald_spot_aim", _on_aim)
	hood.ui.window(TEST_WINDOW, "Test shot", _build_test, {"width": 1000})
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_jobs.clear())
	_forget_old.call_deferred()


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


# ------------------------------------------------------------------ which pictures

## herald_paper: an edition with photos was opened.
func on_paper(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("edition") is Dictionary:
		return
	var edition: Dictionary = data["edition"]
	if edition.get("photos") is Array and not bool(edition.get("weekly", false)):
		_take(int(edition.get("n", 0)), edition["photos"])


## Our copy is unfolding, or a new photo of it came in: {n, photos}.
func _on_list(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("photos") is Array:
		_take(int(data.get("n", 0)), data["photos"])


func _take(n: int, photos: Array) -> void:
	if not is_on() or _off or n <= 0:
		return
	for photo: Variant in photos:
		if not photo is Dictionary or not (photo as Dictionary).get("id") is String or not (photo as Dictionary).get("slot") is Array \
				or (photo["slot"] as Array).size() != 2:
			continue
		var key := "%d:%s" % [n, photo["id"]]
		var shot := String(photo.get("shot", "")) if photo.get("shot") is String else ""
		var job: Dictionary = _jobs.get(key, {"shown": ""})
		if job.has("shot") and String(job["shot"]) == shot and _textures.has(key):
			_deliver(n, String(photo["id"]), _textures[key])   # on the page at once
			continue
		if not _textures.has(key):
			job["shown"] = ""
		job.merge({"n": n, "id": String(photo["id"]), "shot": shot, "slot": [float(photo["slot"][0]), float(photo["slot"][1])], "cut": photo.get("cut"),
			"band": String(photo.get("band", "day")), "weather": String(photo.get("weather", "clear")), "seed": int(photo.get("seed", 0)),
			"place": String(photo.get("place", "")), "caption": String(photo.get("caption", "")), "since": Time.get_ticks_msec()}, true)
		if String(job.get("state", "")) != "bath":
			job["state"] = "wait"
		_jobs[key] = job


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0 or _jobs.is_empty():
		return
	_look_in = LOOK_EVERY
	if not is_on() or _bath >= DEVELOP_MOST:
		return
	var here := _ids_in_view()
	var next := {}
	for key: String in _jobs:   # the page in view first
		var job: Dictionary = _jobs[key]
		if String(job["state"]) == "wait" and _can_print(job) and (next.is_empty() or (here.has(job["id"]) and not here.has(next["id"]))):
			next = job
	if not next.is_empty():
		_print(next)


## parts/photo_box.gd: the pictures this game keeps.
func _box() -> Node:
	return Engine.get_meta(BOX) if Engine.has_meta(BOX) and is_instance_valid(Engine.get_meta(BOX)) else null


## Can this one be printed now? A picture that isn't here is asked for; when it takes too long a drawing goes first.
func _can_print(job: Dictionary) -> bool:
	var shot := String(job["shot"])
	var box := _box()
	if shot == "" or box == null or bool(box.call(&"lost", shot)):
		return String(job["shown"]) == ""
	if bool(box.call(&"has", shot)):
		return true
	box.call(&"want", shot, func() -> void: net.request("herald_photo_get", {"shot": shot}))
	return String(job["shown"]) == "" and Time.get_ticks_msec() - int(job["since"]) > WAIT_MS


func _print(job: Dictionary) -> void:
	job["state"] = "bath"
	_bath += 1
	var shot := String(job["shot"])
	var image: Image = _box().call(&"image", shot) if shot != "" and _box() != null else null
	var drawn := image == null
	image = plate(String(job["place"]).get_slice(":", 0), String(job["band"]), int(job["seed"]), shot_size(job["slot"])) if drawn \
		else cut_for(image, job["slot"], job.get("cut"))
	# a photo has its own rain and fog, from when it was taken; only a drawing gets them here
	var out: Dictionary = await develop_async(image, int(job["seed"]), String(job["weather"]) if drawn else "clear", job["slot"], drawn)
	_bath -= 1
	if bool(out.get("ok", false)):
		job["shown"] = "plate" if drawn else shot
		_say_caption(job, drawn)
		_keep_texture(job, ImageTexture.create_from_image(out["rgb"]))
	else:
		hood.log_info("herald photo %s: %s can't be printed: %s" % [job["id"], shot, out.get("why", "")], "hood_rp")
		job["bad"] = shot   # the slot keeps what it has, or gets a drawing
	if String(job.get("bad", "-")) == String(job["shot"]):
		job["state"] = "done"
		if String(job["shown"]) == "" and not drawn:
			job["shot"] = ""
			job["state"] = "wait"
	else:
		job["state"] = "done" if String(job["shown"]) == String(job["shot"]) or (drawn and String(job["shot"]) == "") else "wait"


## The photo ids of the page the reader looks at.
func _ids_in_view() -> Dictionary:
	var out := {}
	var view: Object = Engine.get_meta(NEWS_META) if Engine.has_meta(NEWS_META) else null
	if view == null or not is_instance_valid(view) or not view.has_method(&"photo_slots"):
		return out
	var page: Variant = view.get(&"_page")
	for slot: Variant in view.call(&"photo_slots"):
		if slot is Dictionary and page is int and absi(int((slot as Dictionary).get("page", 0)) - 1 - int(page)) <= 1:
			out[String((slot as Dictionary).get("id", ""))] = true
	return out


## A photo in the slot's shape, cut and never stretched, as large as the slot is printed, RGBA8. `cut`: [x, y], the middle of what stays
## as shares of the photo (the server's word: its people are in it); the middle of the photo when there is none.
static func cut_for(image: Image, slot: Array, cut: Variant = null) -> Image:
	var at := Vector2(0.5, 0.5)
	if cut is Array and (cut as Array).size() == 2 and (cut[0] is float or cut[0] is int) and (cut[1] is float or cut[1] is int):
		at = Vector2(clampf(float(cut[0]), 0.0, 1.0), clampf(float(cut[1]), 0.0, 1.0))
	var size := shot_size(slot)
	var w := image.get_width()
	var h := image.get_height()
	var wide := mini(w, roundi(h * float(size.x) / size.y))
	var tall := mini(h, roundi(w * float(size.y) / size.x))
	var out := image.get_region(Rect2i(clampi(roundi(w * at.x - wide * 0.5), 0, w - wide), clampi(roundi(h * at.y - tall * 0.5), 0, h - tall), wide, tall))
	out.convert(Image.FORMAT_RGBA8)
	out.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	return out


func _forget_old() -> void:
	for dir: String in DirAccess.get_directories_at(OLD_CACHE) if DirAccess.dir_exists_absolute(OLD_CACHE) else PackedStringArray():
		var path := OLD_CACHE.path_join(dir)
		for f: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(f))
		DirAccess.remove_absolute(path)


func _keep_texture(job: Dictionary, tex: Texture2D) -> void:
	var key := "%d:%s" % [job["n"], job["id"]]
	_textures.erase(key)
	_textures[key] = tex
	while _textures.size() > TEXTURES_KEPT:
		var old := String(_textures.keys()[0])
		_textures.erase(old)
		if Engine.has_meta(NEWS_META) and is_instance_valid(Engine.get_meta(NEWS_META)):
			var held: Variant = (Engine.get_meta(NEWS_META) as Object).get(&"_photo_pictures")
			if held is Dictionary:
				(held as Dictionary).erase(old.get_slice(":", 1))
	_deliver(int(job["n"]), String(job["id"]), tex)


## The caption of the copy in the hands says what stands in the slot.
func _say_caption(job: Dictionary, drawn: bool) -> void:
	var view: Object = Engine.get_meta(NEWS_META) if Engine.has_meta(NEWS_META) else null
	var shown: Variant = view.get(&"_edition") if view != null and is_instance_valid(view) else null
	if not shown is Dictionary or int((shown as Dictionary).get("n", 0)) != int(job["n"]) or not (shown as Dictionary).get("photos") is Array:
		return
	for photo: Variant in shown["photos"]:
		if photo is Dictionary and String((photo as Dictionary).get("id", "")) == String(job["id"]) and String(job["caption"]) != "":
			photo["caption"] = String(job["caption"]).replace("Herald archive photo.", "Herald drawing.").replace("Herald photo.", "Herald drawing.") \
				if drawn else String(job["caption"])


## The picture size: the slot's shape at 1.5 times, at most 1280 by 720.
static func shot_size(slot: Array) -> Vector2i:
	var w := maxf(1.0, float(slot[0]))
	var h := maxf(1.0, float(slot[1]))
	var s := minf(SCALE, minf(float(MAX_SIZE.x) / w, float(MAX_SIZE.y) / h))
	return Vector2i(maxi(8, roundi(w * s)), maxi(8, roundi(h * s)))


## One frame of the city from the camera, in the picture's own light, with everything run time left out and the set of its
## story put in. null when there is nothing to draw (`_why`).
func render(cam: Variant, weather: String, size: Vector2i, band := "day", seed := 0, scene := "") -> Image:
	_why = ""
	var world: Node = WorldRuntime.current
	if DisplayServer.get_name() == "headless":
		_why = "this game draws nothing"
		return null
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		_why = "the city is not there"
		return null
	var pos := _vec((cam as Dictionary).get("pos")) if cam is Dictionary else Vector3.INF
	var rot := _vec((cam as Dictionary).get("rot")) if cam is Dictionary else Vector3.INF
	if pos == Vector3.INF or rot == Vector3.INF:
		_why = "the camera has no place"
		return null
	var far := clampf(float((cam as Dictionary).get("far", 60.0)), 30.0, 120.0)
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
	camera.fov = clampf(float((cam as Dictionary).get("fov", 50.0)), 12.0, 60.0)
	camera.near = 0.2
	camera.far = far
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.cull_mask = PHOTO_MASK
	camera.environment = photo_environment(weather, band, far)
	camera.attributes = CameraAttributesPractical.new()   # none of the world's own exposure
	camera.position = pos
	camera.rotation_degrees = rot
	view.add_child(camera)
	var lamp := DirectionalLight3D.new()
	lamp.name = "HeraldPhotoSun"
	var light: Array = LIGHT.get(band, LIGHT["day"])
	lamp.rotation_degrees = Vector3(-float(light[0]), rot.y + (SUN_SIDE if seed % 2 == 0 else -SUN_SIDE), 0.0)
	lamp.light_energy = float(light[1]) * (0.55 if weather in ["rain", "fog", "cloud"] else 1.0)
	lamp.shadow_enabled = true
	lamp.directional_shadow_max_distance = far
	lamp.visible = false
	view.add_child(lamp)
	var props: Node3D = null
	if SCENES.has(scene):
		props = await build_set(scene, seed)
		if not is_instance_valid(world) or not world.is_inside_tree():
			view.free()
			if props != null:
				props.free()
			_why = "the city is not there"
			return null
		if props != null:
			props.visible = false
			view.add_child(props)
			_stand_set(props, world as Node3D, pos, rot.y, float((cam as Dictionary).get("room", 0.0)))
	add_child(view)
	camera.current = true
	await get_tree().process_frame
	if not is_instance_valid(world):
		view.queue_free()
		_why = "the city is not there"
		return null
	var held := hide_for_shot(hidden_visuals(world))
	var main: Viewport = world.get_viewport()
	var main_mode := -1
	if main is SubViewport and (main as SubViewport).render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		main_mode = SubViewport.UPDATE_ALWAYS
		(main as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED   # its last picture stays up
	lamp.visible = true
	if props != null:
		props.visible = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image: Image = view.get_texture().get_image() if view.get_texture() != null else null
	lamp.visible = false
	if props != null:
		props.visible = false
	unhide(held)
	if main_mode >= 0 and is_instance_valid(main) and (main as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED:
		(main as SubViewport).render_target_update_mode = main_mode
	view.queue_free()   # the camera, the lamp and the set with it
	if image == null or image.is_empty():
		_why = "the graphics card gave no picture"
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


## The picture's own sky, shade and air: a plain grey sky, and a haze that hides where the camera stops seeing.
static func photo_environment(weather: String, band: String, far: float) -> Environment:
	var light: Array = LIGHT.get(band, LIGHT["day"])
	var grey := float(light[2]) * (0.8 if weather in ["rain", "cloud"] else 1.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(grey, grey, grey)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = float(light[3])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(grey, grey, grey)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.fog_depth_end = far * (0.8 if weather == "fog" else 0.98)
	env.fog_depth_begin = far * {"fog": 0.12, "rain": 0.35}.get(weather, 0.75)
	return env


# ------------------------------------------------------------------ the set (things only, for one frame)

## The still things of a story, as one node that is in no tree yet. null when the game has none of them.
func build_set(scene: String, seed: int) -> Node3D:
	var root := Node3D.new()
	root.name = "HeraldPhotoSet"
	var i := 0
	for row: Array in SCENES.get(scene, []):
		var paths: Array = row[0]
		var path := String(paths[posmod(seed / 7 + i * 3, paths.size())])
		i += 1
		var packed: PackedScene = await _load_scene(path)
		var still := still_of(packed)
		if still == null:
			continue
		still.rotation_degrees = Vector3(0.0, float(row[3]), float(row[4]))
		var box := _box_of(still)
		still.position = Vector3(float(row[1]), float(row[5]) - box.position.y, float(row[2]))
		root.add_child(still)
	if root.get_child_count() == 0:
		root.free()
		return null
	return root


func _load_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		return null
	if ResourceLoader.load_threaded_request(path) != OK:
		return null
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	return ResourceLoader.load_threaded_get(path) as PackedScene


## Only what is drawn of a scene: its meshes with their looks, each where it stands in it. The scene itself never enters
## the tree, so nothing of it runs, collides, sounds or is shared, and it is gone at once.
static func still_of(packed: PackedScene) -> Node3D:
	if packed == null or not packed.can_instantiate():
		return null
	var whole := packed.instantiate()
	var out := Node3D.new()
	var stack: Array = [[whole, Transform3D.IDENTITY, true]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var node: Node = top[0]
		var xf: Transform3D = top[1]
		if node is Node3D:
			if not (node as Node3D).visible:
				continue
			if not bool(top[2]):   # the root's own place does not count
				xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var from: MeshInstance3D = node
			var copy := MeshInstance3D.new()
			copy.mesh = from.mesh
			copy.transform = xf
			copy.material_override = from.material_override
			for surface in from.get_surface_override_material_count():
				copy.set_surface_override_material(surface, from.get_surface_override_material(surface))
			out.add_child(copy)
		for child: Node in node.get_children():
			stack.append([child, xf, false])
	whole.free()
	if out.get_child_count() == 0:
		out.free()
		return null
	return out


## The box round a still thing as it is turned, in its parent's space without its position.
static func _box_of(still: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child: Node in still.get_children():
		if child is MeshInstance3D:
			var one: AABB = (Transform3D(still.basis) * (child as MeshInstance3D).transform) * (child as MeshInstance3D).get_aabb()
			box = one if first else box.merge(one)
			first = false
	return box


## The set stands on the ground in front of the camera, facing it.
func _stand_set(props: Node3D, world: Node3D, pos: Vector3, yaw: float, room: float) -> void:
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw))
	var at := pos + ahead * clampf(room - 2.5, SET_NEAR, SET_FAR)
	var y := pos.y - 1.7
	var space := world.get_world_3d().direct_space_state
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.DOWN * 0.2, at + Vector3.DOWN * 4.0, 1))
		if not hit.is_empty():
			y = float((hit["position"] as Vector3).y)
	props.position = Vector3(at.x, y, at.z)
	props.rotation_degrees = Vector3(0.0, yaw, 0.0)


# ------------------------------------------------------------------ a drawn picture, when no photo comes

## A drawing of that kind of place, greys on RGBA8, the same for the same seed. It goes through the same press as a photo.
static func plate(kind: String, band: String, seed: int, size: Vector2i) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var w := size.x
	var h := size.y
	var night := band == "night"
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:   # the sky, lighter to the ground
		var g := (0.12 + 0.2 * y / h) if night else (0.66 + 0.3 * y / h)
		image.fill_rect(Rect2i(0, y, w, 1), Color(g, g, g))
	var ground := int(h * 0.78)
	var x := -int(rng.randf() * w * 0.06)
	while x < w:   # a row of houses behind
		var wide := int(w * rng.randf_range(0.07, 0.16))
		var tall := int(h * rng.randf_range(0.28, 0.62))
		var wall := rng.randf_range(0.3, 0.52)
		image.fill_rect(Rect2i(x, ground - tall, wide - 2, tall), Color(wall, wall, wall))
		var step := maxi(8, int(h * 0.075))
		for wy in range(ground - tall + step / 2, ground - step, step):
			for wx in range(x + step / 2, x + wide - step / 2 - 2, step):
				var lit := rng.randf() < 0.45
				var pane := 0.92 if lit == night else 0.12
				image.fill_rect(Rect2i(wx, wy, maxi(3, step * 4 / 9), maxi(4, step * 5 / 9)), Color(pane, pane, pane))
		x += wide
	image.fill_rect(Rect2i(0, ground, w, h - ground), Color(0.34, 0.34, 0.34))
	image.fill_rect(Rect2i(0, ground, w, maxi(2, h / 60)), Color(0.75, 0.75, 0.75))
	var mid := w / 2
	match kind:
		"shop", "trade", "depot":
			var fw := int(minf(w * 0.5, h * 1.1))
			var fh := int(h * 0.52)
			var left := mid - fw / 2
			image.fill_rect(Rect2i(left, ground - fh, fw, fh), Color(0.62, 0.62, 0.62))
			image.fill_rect(Rect2i(left, ground - fh, fw, fh / 6), Color(0.1, 0.1, 0.1))
			image.fill_rect(Rect2i(left + fw / 12, ground - fh * 5 / 9, fw / 2, fh * 4 / 9), Color(0.95, 0.95, 0.95) if night else Color(0.16, 0.16, 0.16))
			image.fill_rect(Rect2i(left + fw * 2 / 3, ground - fh * 11 / 18, fw / 5, fh * 11 / 18), Color(0.1, 0.1, 0.1))
			for i in 12:   # the awning
				var stripe := 0.95 if i % 2 == 0 else 0.2
				image.fill_rect(Rect2i(left + i * fw / 12, ground - fh * 5 / 6, fw / 12 + 1, fh / 7), Color(stripe, stripe, stripe))
		"bank":
			var bw := int(minf(w * 0.55, h * 1.3))
			var bh := int(h * 0.55)
			var side := mid - bw / 2
			image.fill_rect(Rect2i(side, ground - bh, bw, bh), Color(0.3, 0.3, 0.3))
			for i in 6:
				image.fill_rect(Rect2i(side + bw / 24 + i * bw / 6, ground - bh * 3 / 4, bw / 12, bh * 3 / 4), Color(0.9, 0.9, 0.9))
			for i in bh / 5:   # the gable
				var run := int(bw * 1.06 * i / maxf(1.0, bh / 5.0))
				image.fill_rect(Rect2i(mid - run / 2, ground - bh - bh / 5 + i, run, 1), Color(0.82, 0.82, 0.82))
			for i in 4:
				image.fill_rect(Rect2i(side - i * bw / 40, ground + i * h / 60, bw + i * bw / 20, h / 60), Color(0.9 - 0.12 * i, 0.9 - 0.12 * i, 0.9 - 0.12 * i))
		"harbour":
			image.fill_rect(Rect2i(0, ground - h / 10, w, h - ground + h / 10), Color(0.2, 0.2, 0.2))
			for i in 90:
				var gleam := rng.randf_range(0.5, 0.9)
				image.fill_rect(Rect2i(int(rng.randf() * w), ground - h / 12 + int(rng.randf() * (h - ground + h / 12)), int(w * rng.randf_range(0.01, 0.05)), 2),
					Color(gleam, gleam, gleam))
			for i in h / 8:   # a hull
				image.fill_rect(Rect2i(w / 4 + i, ground - h / 6 + i, w / 3 - i * 2, 1), Color(0.05, 0.05, 0.05))
			image.fill_rect(Rect2i(w / 3, ground - h / 3, w / 10, h / 6), Color(0.85, 0.85, 0.85))
			image.fill_rect(Rect2i(w * 3 / 4, h / 6, maxi(3, w / 90), ground - h / 6), Color(0.08, 0.08, 0.08))
			image.fill_rect(Rect2i(w * 5 / 9, h / 6, w / 3, maxi(3, h / 50)), Color(0.08, 0.08, 0.08))
		"garage":
			var gw := int(w * 0.6)
			for i in 4:
				image.fill_rect(Rect2i(mid - gw / 2, ground - (i + 1) * h / 7, gw, h / 14), Color(0.82, 0.82, 0.82))
				image.fill_rect(Rect2i(mid - gw / 2, ground - (i + 1) * h / 7 + h / 14, gw, h / 14), Color(0.07, 0.07, 0.07))
				for k in 7:
					image.fill_rect(Rect2i(mid - gw / 2 + k * gw / 7, ground - (i + 1) * h / 7, maxi(3, gw / 60), h / 7), Color(0.6, 0.6, 0.6))
		_:
			for y in range(ground, h):   # a road to the houses
				var run := int(w * (0.1 + 0.8 * (y - ground) / maxf(1.0, h - ground)))
				image.fill_rect(Rect2i(mid - run / 2, y, run, 1), Color(0.18, 0.18, 0.18))
				if (y - ground) / maxi(2, h / 24) % 2 == 0:
					image.fill_rect(Rect2i(mid - maxi(1, run / 60), y, maxi(2, run / 30), 1), Color(0.95, 0.95, 0.95))
			for i in 2:
				var pole := mid + (-1 if i == 0 else 1) * w / 4
				image.fill_rect(Rect2i(pole, h / 5, maxi(3, w / 140), ground - h / 5 + h / 20), Color(0.06, 0.06, 0.06))
				image.fill_rect(Rect2i(pole - w / 40, h / 5, w / 20, maxi(3, h / 40)), Color(0.98, 0.98, 0.98) if night else Color(0.06, 0.06, 0.06))
	return image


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
		var sun: Variant = world.get(&"sun")   # the picture has a light of its own
		if sun is Node and is_instance_valid(sun):
			roots.append(sun)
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

func develop_async(image: Image, seed: int, weather: String, _slot: Array, drawn := false) -> Dictionary:
	var box := {"rgba": image.get_data(), "w": image.get_width(), "h": image.get_height(), "seed": seed, "weather": weather, "drawn": drawn}
	var task := WorkerThreadPool.add_task(_develop_task.bind(box), false, "herald photo")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if not bool(box.get("ok", false)):
		return {"ok": false, "why": box.get("why", "")}
	return {"ok": true, "rgb": Image.create_from_data(box["w"], box["h"], false, Image.FORMAT_RGB8, box["rgb"])}


## On a worker thread: only `box` and static functions.
func _develop_task(box: Dictionary) -> void:
	var made := develop(box["rgba"], int(box["w"]), int(box["h"]), int(box["seed"]), String(box["weather"]), bool(box.get("drawn", false)))
	box["ok"] = made["ok"]
	box["why"] = made.get("why", "")
	if bool(made["ok"]):
		box["rgb"] = colour(made["ink"])


## RGBA8 bytes of a shot -> {ok, ink: PackedByteArray (L8, 255 paper, 0 ink), why}. The same input and seed always
## give the same bytes. `drawn`: one of our own drawings (plate), which is a picture whatever its size and tones.
static func develop(rgba: PackedByteArray, w: int, h: int, seed: int, weather: String, drawn := false) -> Dictionary:
	var count := w * h
	if count <= 0 or rgba.size() < count * 4:
		return {"ok": false, "why": "no picture"}
	# grey, by the engine itself: a loop over every pixel is what takes the time
	var shot := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba if rgba.size() == count * 4 else rgba.slice(0, count * 4))
	shot.convert(Image.FORMAT_L8)
	var lum := shot.get_data()
	var bins := PackedInt32Array()
	bins.resize(256)
	var counted := 0
	for i in range(0, count, 3):
		bins[lum[i]] += 1
		counted += 1
	# levels from the 1st to the 98th hundredth
	var lo := _percentile(bins, counted, 0.01)
	var hi := _percentile(bins, counted, 0.985)
	var span := maxf(8.0, hi - lo)
	# a picture or not: one tone, or no edges
	var parts := PackedInt32Array()
	parts.resize(16)
	for l in 256:
		parts[clampi(int((l - lo) / span * 16.0), 0, 15)] += bins[l]
	var most := 0
	for sum: int in parts:
		most = maxi(most, sum)
	if not drawn and (hi - lo < SPAN_MIN or float(most) > ONE_TONE * counted):
		return {"ok": false, "why": "one tone"}
	var steps := 0.0
	var looked := 0
	for y in range(0, h - 1, 3):
		for x in range(0, w - 1, 3):
			var i := y * w + x
			steps += absi(lum[i] - lum[i + 1]) + absi(lum[i] - lum[i + w])
			looked += 2
	if not drawn and (looked == 0 or steps / looked < EDGES_MIN * span):
		return {"ok": false, "why": "no edges"}
	var dim := clampf((DIM_FROM - hi) / (DIM_FROM - DIM_FULL), 0.0, 1.0)
	var to_tone := lerpf(TONE_MIDDLE, DIM_MIDDLE, dim)
	var pull := lerpf(TONE_PULL, DIM_PULL, dim)
	var detail := DIM_DETAIL * dim
	var soft := lum
	if detail > 0.0:
		var fine: Image = shot.duplicate()
		fine.resize(ceili(w / float(DETAIL_PX)), ceili(h / float(DETAIL_PX)), Image.INTERPOLATE_TRILINEAR)
		fine.resize(w, h, Image.INTERPOLATE_BILINEAR)
		soft = fine.get_data()
	# how dark each part of the picture is, and by that how much it is lifted: a street in the shade under a white sky, or a
	# shop by night beside its lamps, keeps its people and cars instead of printing black
	var small: Image = shot.duplicate()
	var gw := ceili(w / float(PART_PX))
	var gh := ceili(h / float(PART_PX))
	small.resize(gw, gh, Image.INTERPOLATE_TRILINEAR)
	small.resize(maxi(2, gw / 2), maxi(2, gh / 2), Image.INTERPOLATE_BILINEAR)   # soft from one part to the next
	small.convert(Image.FORMAT_RGBAF)
	small.resize(w, h, Image.INTERPOLATE_CUBIC)
	small.convert(Image.FORMAT_L8)
	var around := small.get_data()
	var lift_of := PackedInt32Array()     # by the tone around: the row of the table
	lift_of.resize(256)
	var goal_of := PackedFloat32Array()   # and what that tone is brought to
	goal_of.resize(256)
	for l in 256:
		var a := clampf((l - lo) / span, 0.012, 0.95)
		goal_of[l] = pow(a, 1.0 - pull) * pow(to_tone, pull)
		var lift := clampf(log(goal_of[l]) / log(a), LIFT_LEAST, LIFT_MOST)
		lift_of[l] = clampi(roundi((lift - LIFT_LEAST) / (LIFT_MOST - LIFT_LEAST) * (TONE_STEPS - 1)), 0, TONE_STEPS - 1) * 256
	var table := PackedFloat32Array()
	table.resize(256 * TONE_STEPS)
	for k in TONE_STEPS:
		var lift := lerpf(LIFT_LEAST, LIFT_MOST, float(k) / (TONE_STEPS - 1))
		for l in 256:
			table[k * 256 + l] = pow(clampf((l - lo) / span, 0.0, 1.0), lift)
	var curve := PackedFloat32Array()     # a soft press curve, and fog or rain lifts the blacks
	curve.resize(256)
	var haze: float = {"fog": 0.12, "rain": 0.05}.get(weather, 0.0)
	for l in 256:
		var t := haze + (1.0 - haze) * l / 255.0
		curve[l] = t * t * (3.0 - 2.0 * t) * 0.3 + t * 0.7
	if weather == "rain":   # thin light streaks
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var bright := int(0.35 * span)
		for s in maxi(20, count / 4000):
			var x0 := rng.randf() * w
			var y0 := rng.randf() * h
			var length := rng.randi_range(10, 30)
			for k in length:
				var px := int(x0 + k * 0.3)
				var py := int(y0 + k)
				if px >= 0 and px < w and py >= 0 and py < h:
					lum[py * w + px] = mini(255, lum[py * w + px] + bright)
	# grain (a sheet of GRAIN by GRAIN from the seed), the dark edges, and the halftone screen at 45 degrees
	var grain := PackedFloat32Array()
	grain.resize(GRAIN * GRAIN)
	for i in GRAIN * GRAIN:
		grain[i] = (_noise(i % GRAIN, i / GRAIN, seed) - 0.5) * 0.08
	var edge := PackedFloat32Array()
	edge.resize(w)
	for x in w:
		edge[x] = pow((x - w * 0.5) / (w * 0.5), 2.0) * 0.11
	var half := CELL * 0.5
	var falling := PackedFloat32Array()   # by x + y: how far from the middle of its cell, squared
	falling.resize(w + h)
	var rising := PackedFloat32Array()    # by x - y + h
	rising.resize(w + h + 1)
	for i in w + h:
		falling[i] = pow(fposmod(i * 0.70710678, CELL) - half, 2.0)
	for i in w + h + 1:
		rising[i] = pow(fposmod((i - h) * 0.70710678, CELL) - half, 2.0)
	var dot := _dots()
	var ink := PackedByteArray()
	ink.resize(count)
	for y in h:
		var row := y * w
		var strip := (y % GRAIN) * GRAIN
		var side := 1.0 - pow((y - h * 0.5) / (h * 0.5), 2.0) * 0.11
		for x in w:
			var near := around[row + x]
			var tones := lift_of[near]
			var t := table[tones + lum[row + x]]
			t = curve[clampi(int((t + (t - goal_of[near]) * LOCAL + (t - table[tones + soft[row + x]]) * detail) * 255.0), 0, 255)] * (side - edge[x]) + grain[strip + x % GRAIN]
			var cover := dot[clampi(int(t * 255.0), 0, 255)] - sqrt(falling[x + y] + rising[x - y + h])
			ink[row + x] = 255 if cover <= 0.0 else (0 if cover >= 1.0 else int((1.0 - cover) * 255.0))
	return {"ok": true, "ink": ink}


## By tone: the radius (and half a pixel) of the dot that covers just that much of its cell. Dots meet and fill up long
## before the darkest tone, so it is measured on a cell and not reckoned from the circle: else every shadow prints black.
static func _dots() -> PackedFloat32Array:
	var far := PackedFloat32Array()
	for i in 14:
		for k in 14:
			far.append(Vector2((i + 0.5) / 14.0 - 0.5, (k + 0.5) / 14.0 - 0.5).length() * CELL)
	var out := PackedFloat32Array()
	out.resize(256)
	var radius := 0.0
	var tone := 255
	while tone >= 0:
		var cover := 0.0
		for d: float in far:
			cover += clampf(radius - d, 0.0, 1.0)
		cover /= far.size()
		while tone >= 0 and cover >= 1.0 - tone / 255.0:
			out[tone] = radius
			tone -= 1
		radius += 0.04
	return out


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
	var table := PackedInt32Array()
	table.resize(256)
	var dark := int(INK * 255.0)
	for i in 256:
		var t := i / 255.0
		var red := int(dark + (int(PAPER.r * 255.0) - dark) * t)
		var green := int(dark + (int(PAPER.g * 255.0) - dark) * t)
		var blue := int(dark + (int(PAPER.b * 255.0) - dark) * t)
		table[i] = red | (green << 8) | (blue << 16)
	if ink.is_empty():
		return PackedByteArray()
	var rows := ceili(ink.size() / 1024.0)   # as a picture 1024 wide, so the engine takes the fourth byte off
	var out := PackedInt32Array()
	out.resize(rows * 1024)
	for i in ink.size():
		out[i] = table[ink[i]]
	var image := Image.create_from_data(1024, rows, false, Image.FORMAT_RGBA8, out.to_byte_array())
	image.convert(Image.FORMAT_RGB8)
	return image.get_data().slice(0, ink.size() * 3)


## The Discord image: grey, PNG_WIDTH wide (an upright one PNG_WIDTH high), the slot's shape, under PNG_MAX bytes (fewer greys when it is not).
static func press_png(ink: PackedByteArray, w: int, h: int, slot: Array) -> PackedByteArray:
	var image := Image.create_from_data(w, h, false, Image.FORMAT_L8, ink)
	var width := mini(PNG_WIDTH, roundi(PNG_WIDTH * float(slot[0]) / maxf(1.0, float(slot[1]))))
	var height := roundi(width * float(slot[1]) / maxf(1.0, float(slot[0])))
	image.resize(width, height, Image.INTERPOLATE_BILINEAR)
	var data := image.get_data()
	var paper_l := 0.2126 * PAPER.r + 0.7152 * PAPER.g + 0.0722 * PAPER.b
	for step: int in [1, 16, 32]:
		var grey := PackedByteArray()
		grey.resize(data.size())
		for i in data.size():
			var g := int((INK + (paper_l - INK) * data[i] / 255.0) * 255.0)
			grey[i] = (g / step) * step
		var png := Image.create_from_data(width, height, false, Image.FORMAT_L8, grey).save_png_to_buffer()
		if png.size() <= PNG_MAX:
			return png
	return PackedByteArray()


# ------------------------------------------------------------------ to the sheet

func _deliver(n: int, id: String, tex: Texture2D) -> void:
	photo_ready.emit(n, id, tex)
	if not Engine.has_meta(NEWS_META):
		return
	var view: Object = Engine.get_meta(NEWS_META)
	if view == null or not is_instance_valid(view) or not view.has_method(&"put_photo"):
		return
	view.call(&"put_photo", id, tex)   # an id is one of a kind, so a copy that is not open yet finds it when it is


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


## /herald spot test: the shot at once, in the light it is asked for, shown full size.
func _on_test(data: Variant) -> void:
	if not data is Dictionary or not is_on() or _busy:
		return
	var d: Dictionary = data
	var slot: Array = d.get("slot", [642.7, 228.0]) if d.get("slot") is Array else [642.7, 228.0]
	_busy = true
	var image: Image = await render(d, String(d.get("weather", "clear")), shot_size(slot), String(d.get("band", "day")),
		int(d.get("seed", 0)))
	var out := {}
	if image != null:
		out = await develop_async(image, int(d.get("seed", 0)), String(d.get("weather", "clear")), slot)
	_busy = false
	if out.is_empty() or not bool(out.get("ok", false)):
		hood.ui.toast("No picture from %s: %s." % [d.get("id", ""), _why if out.is_empty() else out.get("why", "")], 3)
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
