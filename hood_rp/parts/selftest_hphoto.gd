extends Node
## Tester checks for the Herald's city photos (server modules/herald_photos.gd and data/herald_photo_spots.gd, checks in
## data/herald_photo_checks.gd; client parts/herald_camera.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. The tester is headless, so no
## real picture is made here (HPHOTO hand checks do that); everything else runs on made up data.
##
## Checks:
##   hphoto_engine    herald_photos_selftest: the server's own checks all pass (photo_spots_safe, photo_pick,
##                    photo_fields, photo_private, photo_caption, photo_store, photo_files,
##                    photo_agent, photo_rate, photo_wishes, photo_choose, photo_shapes, photo_full, photo_slots, photo_untouched, photo_auto,
##                    photo_bound, photo_found: too few cameras in the real city fail).
##   hphoto_live      the real path on this server: the mod found its own cameras with no staff (waits for it), most shops
##                    and districts have one, and the paper on sale has photos, each in a slot of its layout.
##   hphoto_set       the still things of a story: every scene of SCENES gives meshes alone (no script, no body), standing
##                    on the ground; an unknown one gives none.
##   hphoto_plate     a drawing of every kind of place prints; a slot without a picture gets one: never nothing.
##   hphoto_ink       a dark street by night and a bright one: the printed picture keeps its middle tones, a figure in the
##                    dark stands out from the wall behind it, and little is plain black.
##   hphoto_fetch     parts/photo_box.gd: a picture that comes in parts, out of order, is put together and kept, and takes the
##                    drawing's place in the slot; bad parts and one nobody asked for are refused.
##   hphoto_hidden    what a shot hides: our own stand-ins in the hidden group and the tester's own body are collected,
##                    a plain thing is not; hiding moves them to the hidden layer with no shadow, the photo camera leaves
##                    that layer, the insides and first person out and keeps the world's layer; all is given back after.
##   hphoto_same      the same shot and seed developed twice: the same bytes; another seed: other grain; ink on paper.
##   hphoto_band      every light band has its own light and air, the same for everybody, and no picture is handed to the
##                    sheet before it is made.
##   hphoto_fallback  one tone or no edges is not a picture; a headless or world-less render gives none; the Discord
##                    image is grey, 480 wide, of the slot's shape and small enough.
##   hphoto_cost      the print at most 1280 by 720 in every slot's own shape, a cut keeps the side it is told, the largest picture printed in DEVELOP_MS (on a worker thread).

const CHECKS := ["hphoto_engine", "hphoto_hidden", "hphoto_same", "hphoto_band", "hphoto_fallback", "hphoto_cost",
	"hphoto_live", "hphoto_set", "hphoto_plate", "hphoto_ink", "hphoto_fetch"]
const ENGINE_CHECKS := ["photo_spots_safe", "photo_pick", "photo_fields", "photo_private", "photo_caption", "photo_store",
	"photo_files", "photo_agent", "photo_rate", "photo_wishes", "photo_choose", "photo_shapes", "photo_full",
	"photo_slots", "photo_untouched", "photo_auto", "photo_bound", "photo_found", "photo_post"]
const LIVE_WAIT := 240.0        # the cameras are looked for in the background from 20 s after the start
const SHOPS_MIN := 12
const STREETS_MIN := 13          # of 19: what main has. Homes, gang places and the Lucky 14 stand too close together in some; those borrow a neighbour's
const DEVELOP_MS := 2000
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("herald_photos_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"hphoto_engine":
			return await _check_engine()
		"hphoto_hidden":
			return await _check_hidden()
		"hphoto_same":
			return _check_same()
		"hphoto_band":
			return _check_band()
		"hphoto_fallback":
			return await _check_fallback()
		"hphoto_cost":
			return _check_cost()
		"hphoto_live":
			return await _check_live()
		"hphoto_set":
			return await _check_set()
		"hphoto_plate":
			return await _check_plate()
		"hphoto_ink":
			return _check_ink()
		"hphoto_fetch":
			return await _check_fetch()
	return _done(["no such check"], "")


## parts/herald_camera.gd
func _part() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("herald_camera") if views is Dictionary else null


func _check_engine() -> Dictionary:
	if not net.feature_on("herald_photos"):
		return _skip("herald_photos is off on this server")
	var since := _engine.size()
	if not net.request("herald_photos_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_hidden() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var holder := Node3D.new()
	holder.name = "HoodRpPhotoTest"
	get_tree().root.add_child(holder)
	holder.global_position = Vector3(0.0, -600.0, 0.0)
	var hidden_root := Node3D.new()
	hidden_root.add_to_group(&"hood_rp_photo_hidden")
	holder.add_child(hidden_root)
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	hidden_root.add_child(body)
	var tag := Label3D.new()
	tag.text = "name"
	hidden_root.add_child(tag)
	var lamp := OmniLight3D.new()
	hidden_root.add_child(lamp)
	var city := MeshInstance3D.new()
	city.mesh = BoxMesh.new()
	city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(city)
	await get_tree().process_frame
	var list: Array = part.call(&"hidden_visuals", null)
	for v: Node in [body, tag, lamp]:
		if not list.has(v):
			bad.append("%s is not hidden" % v.get_class())
	if list.has(city):
		bad.append("a plain thing of the city is hidden")
	var me: Variant = UIManager.local_player
	var mine := 0
	if me is Node and is_instance_valid(me):
		for v: Node in (me as Node).find_children("*", "VisualInstance3D", true, false):
			mine += 1
			if not list.has(v):
				bad.append("a part of the tester's own body is not hidden: %s" % v.name)
				break
	for group: StringName in [&"player", &"npc", &"vehicle", &"placed_prop"]:
		if not (part.get(&"HIDE_GROUPS") as Array).has(group):
			bad.append("group %s is not hidden" % group)
	var layers_before := [body.layers, tag.layers]
	var held: Array = part.call(&"hide_for_shot", [body, tag, lamp])
	if body.layers != int(part.get(&"HIDDEN_BIT")) or tag.layers != int(part.get(&"HIDDEN_BIT")):
		bad.append("not moved to the hidden layer")
	if body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		bad.append("a hidden body still casts a shadow")
	if lamp.visible:
		bad.append("a hidden light still shines")
	var mask := int(part.get(&"PHOTO_MASK"))
	if mask & int(part.get(&"HIDDEN_BIT")) != 0 or mask & 1 == 0 or mask & int(part.get(&"FP_MASK")) != 0 \
			or mask & int(part.get(&"INTERIOR_MASK")) != 0:
		bad.append("the photo camera's mask is %d" % mask)
	part.call(&"unhide", held)
	if [body.layers, tag.layers] != layers_before or body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not lamp.visible:
		bad.append("not given back after the shot")
	holder.queue_free()
	return _done(bad, "%d things hidden, %d of the tester's own" % [list.size(), mine])


## A made up shot: a gradient with a few blocks, RGBA8 bytes.
static func _picture(w: int, h: int) -> PackedByteArray:
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var g := float(x) / w * 0.7 + 0.15
			if (x / 37 + y / 23) % 3 == 0:
				g = 0.9 - g * 0.5
			image.set_pixel(x, y, Color(g, g * 0.95, g * 0.9))
	return image.get_data()


func _check_same() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var w := 160
	var h := 90
	var shot := _picture(w, h)
	var a: Dictionary = part.call(&"develop", shot, w, h, 1234, "clear")
	var b: Dictionary = part.call(&"develop", shot, w, h, 1234, "clear")
	var c: Dictionary = part.call(&"develop", shot, w, h, 99, "clear")
	var r1: Dictionary = part.call(&"develop", shot, w, h, 1234, "rain")
	var r2: Dictionary = part.call(&"develop", shot, w, h, 1234, "rain")
	if not bool(a["ok"]) or not bool(c["ok"]) or not bool(r1["ok"]):
		return _done(["a good picture was refused: %s" % a.get("why", "")], "")
	if a["ink"] != b["ink"] or r1["ink"] != r2["ink"]:
		bad.append("the same shot and seed gave other bytes")
	if a["ink"] == c["ink"]:
		bad.append("another seed gave the same grain")
	if a["ink"] == r1["ink"]:
		bad.append("rain changed nothing")
	if (a["ink"] as PackedByteArray).size() != w * h:
		bad.append("the ink map is %d bytes" % (a["ink"] as PackedByteArray).size())
	var rgb: PackedByteArray = part.call(&"colour", a["ink"])
	var paper: Color = part.get(&"PAPER")
	var ink_level := int(float(part.get(&"INK")) * 255.0)
	for i in range(0, rgb.size(), 3):
		if rgb[i] < ink_level - 1 or rgb[i] > int(paper.r * 255.0) + 1:
			bad.append("a pixel outside ink and paper: %d" % rgb[i])
			break
	return _done(bad, "%d by %d, seeded" % [w, h])


func _check_band() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var seen := {}
	for band: String in ["morning", "day", "evening", "night"]:
		if not (part.get(&"LIGHT") as Dictionary).has(band):
			bad.append("no light for %s" % band)
			continue
		var env: Environment = part.call(&"photo_environment", "clear", band, 60.0)
		var again: Environment = part.call(&"photo_environment", "clear", band, 60.0)
		if env.background_mode != Environment.BG_COLOR or env.background_color != again.background_color:
			bad.append("%s: the sky is not the picture's own" % band)
		seen[env.background_color] = true
		var fog: Environment = part.call(&"photo_environment", "fog", band, 60.0)
		if fog.fog_depth_begin >= env.fog_depth_begin or env.fog_depth_end > 60.0:
			bad.append("%s: the haze" % band)
	if seen.size() != 4:
		bad.append("two bands have the same sky")
	if part.call(&"photo_texture", 999999, "p1") != null:
		bad.append("a picture before it was made")
	return _done(bad, "four bands")


func _check_fallback() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var w := 120
	var h := 60
	var flat := Image.create(w, h, false, Image.FORMAT_RGBA8)
	flat.fill(Color(0.4, 0.4, 0.4))
	var got: Dictionary = part.call(&"develop", flat.get_data(), w, h, 1, "clear")
	if bool(got["ok"]):
		bad.append("one tone was taken as a picture")
	var soft := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var g := 0.2 + 0.6 * float(x) / w
			soft.set_pixel(x, y, Color(g, g, g))
	got = part.call(&"develop", soft.get_data(), w, h, 1, "clear")
	if bool(got["ok"]):
		bad.append("a picture with no edges was taken")
	got = part.call(&"develop", PackedByteArray(), w, h, 1, "clear")
	if bool(got["ok"]):
		bad.append("no bytes was taken")
	var none: Variant = await part.call(&"render", {"pos": [0, 0, 0], "rot": [0, 0, 0], "fov": 50.0, "far": 60.0}, "clear", Vector2i(64, 32))
	if DisplayServer.get_name() == "headless" and none != null:
		bad.append("a headless client made a picture")
	var shot := _picture(240, 86)
	var made: Dictionary = part.call(&"develop", shot, 240, 86, 5, "clear")
	if bool(made["ok"]):
		var png: PackedByteArray = part.call(&"press_png", made["ink"], 240, 86, [642.7, 228.0])
		var image := Image.new()
		if png.is_empty() or image.load_png_from_buffer(png) != OK:
			bad.append("no Discord image")
		elif image.get_format() != Image.FORMAT_L8 or image.get_width() != 480 or image.get_height() != roundi(480.0 * 228.0 / 642.7) \
				or png.size() > int(part.get(&"PNG_MAX")):
			bad.append("the Discord image is %s %dx%d, %d bytes" % [image.get_format(), image.get_width(), image.get_height(), png.size()])
	else:
		bad.append("the made up shot was refused")
	return _done(bad, "the drawn art stays when there is no picture")


func _check_cost() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var big := _picture(1280, 551)
	var began := Time.get_ticks_msec()
	part.call(&"develop", big, 1280, 551, 3, "clear")
	var took := Time.get_ticks_msec() - began
	if took > DEVELOP_MS:
		bad.append("the largest usual picture took %d ms to develop" % took)
	for slot: Array in [[642.7, 228.0], [642.7, 366.0], [309.3, 196.0], [642.7, 334.0], [476.0, 228.0],
			[600.0, 341.7], [976.0, 420.0], [472.0, 299.1], [976.0, 380.0], [640.0, 364.5], [472.0, 621.0], [304.0, 243.2]]:
		var size: Vector2i = part.call(&"shot_size", slot)
		if size.x > 1280 or size.y > 720 or absf(float(size.x) / size.y - slot[0] / slot[1]) > 0.02:
			bad.append("slot %s gives %s" % [str(slot), str(size)])
	var wide := Image.create(964, 549, false, Image.FORMAT_RGB8)
	wide.fill_rect(Rect2i(0, 0, 200, 549), Color.WHITE)   # somebody at the left edge
	var left: Image = part.call(&"cut_for", wide, [304.0, 243.2], [0.36, 0.5])
	var middle: Image = part.call(&"cut_for", wide, [304.0, 243.2])
	if left.get_size() != Vector2i(456, 365) or left.get_pixel(20, 100).r < 0.9 or left.get_pixel(400, 100).r > 0.1:
		bad.append("a cut to the left lost what is there")
	if middle.get_pixel(20, 100).r < 0.9 or left.get_pixel(110, 100).r < 0.9 or middle.get_pixel(110, 100).r > 0.1:
		bad.append("the middle cut is not in the middle")
	return _done(bad, "sizes and cuts; the largest picture develops in %d ms" % took)


func _check_live() -> Dictionary:
	if not net.feature_on("herald_photos"):
		return _skip("herald_photos is off on this server")
	var waited := 0.0
	var live := {}
	while waited < LIVE_WAIT:
		var since := _engine.size()
		net.request("herald_photos_selftest", {"live": true})
		var step := 0.0
		while _engine.size() <= since and step < WAIT:
			await get_tree().create_timer(0.2, true, false, true).timeout
			step += 0.2
		if _engine.size() > since and _engine[-1].get("live") is Dictionary:
			live = _engine[-1]["live"]
			if bool(live.get("planned", false)):
				break
		await get_tree().create_timer(5.0, true, false, true).timeout
		waited += step + 5.0
	if live.is_empty() or not bool(live.get("planned", false)):
		return _done(["the server found no cameras within %.0f s" % LIVE_WAIT], "")
	var bad: Array = []
	if int(live.get("shops", 0)) < SHOPS_MIN:
		bad.append("%d shops have a camera, %d wanted; without: %s" % [int(live.get("shops", 0)), SHOPS_MIN, live.get("skipped", "")])
	if int(live.get("districts", 0)) < STREETS_MIN:
		bad.append("%d districts have a street view" % int(live.get("districts", 0)))
	if int(live.get("n", 0)) > 0 and int(live.get("slots", 0)) > 0 and int(live.get("bound", 0)) < 1:
		bad.append("No. %d has %d slots and no photo in them" % [int(live["n"]), int(live["slots"])])
	if int(live.get("bound", 0)) != int(live.get("photos", 0)) and int(live.get("slots", 0)) > 0:
		bad.append("%d photos, %d in a slot" % [int(live.get("photos", 0)), int(live.get("bound", 0))])
	return _done(bad, "%d shops, %d other places, %d street views in %d districts; No. %d: %d photos in %d slots, %d of them drawn, %d pictures kept; without: %s" % [
		int(live.get("shops", 0)), int(live.get("others", 0)), int(live.get("streets", 0)), int(live.get("districts", 0)),
		int(live.get("n", 0)), int(live.get("bound", 0)), int(live.get("slots", 0)), int(live.get("drawn", 0)), int(live.get("library", 0)), live.get("skipped", "")])


func _check_set() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var told: Array = []
	for scene: String in (part.get(&"SCENES") as Dictionary):
		var root: Variant = await part.call(&"build_set", scene, 11)
		if not root is Node3D:
			bad.append("%s gave nothing" % scene)
			continue
		var meshes := 0
		for node: Node in (root as Node).find_children("*", "", true, false):
			if node.get_script() != null or node is CollisionObject3D:
				bad.append("%s holds more than a picture: %s" % [scene, node.get_class()])
				break
			meshes += 1 if node is MeshInstance3D else 0
		for still: Node in (root as Node).get_children():
			var box: AABB = part.call(&"_box_of", still)
			var low := (still as Node3D).position.y + box.position.y
			if low < -0.01 or low > 0.5:
				bad.append("%s: a thing %.2f m off the ground" % [scene, low])
		told.append("%s %d" % [scene, meshes])
		(root as Node).free()
	if await part.call(&"build_set", "nothing", 1) != null:
		bad.append("an unknown set gave something")
	return _done(bad, "meshes: " + ", ".join(PackedStringArray(told)))


func _check_plate() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	for kind: String in ["shop", "bank", "street", "harbour", "garage", "depot", "trade", ""]:
		for band: String in ["day", "night"]:
			var image: Image = part.call(&"plate", kind, band, 77, Vector2i(320, 160))
			var made: Dictionary = part.call(&"develop", image.get_data(), 320, 160, 77, "clear")
			if not bool(made["ok"]):
				bad.append("the drawing of %s by %s: %s" % [kind, band, made.get("why", "")])
	if not net.feature_on("herald_photos"):
		return _done(bad, "eight kinds drawn; herald_photos is off, so no slot was tried")
	part.call(&"_take", 999998, [_row_of(999998, "", "shop:Test")])
	await _until_picture(part, 999998)
	if part.call(&"photo_texture", 999998, "999998_test") == null:
		bad.append("the slot would stay empty")
	_forget(part, 999998)
	return _done(bad, "eight kinds drawn, one put in a slot")


static func _row_of(n: int, shot: String, place: String) -> Dictionary:
	return {"id": "%d_test" % n, "shot": shot, "slot": [309.3, 196.0], "band": "day", "weather": "clear", "seed": 5, "place": place,
		"caption": "Test, midday. Herald photo."}


func _until_picture(part: Node, n: int, old: Variant = null) -> void:
	var waited := 0.0
	while waited < 8.0 and (part.call(&"photo_texture", n, "%d_test" % n) == null or part.call(&"photo_texture", n, "%d_test" % n) == old):
		await get_tree().create_timer(0.1, true, false, true).timeout
		waited += 0.1


func _forget(part: Node, n: int) -> void:
	for holder: StringName in [&"_textures", &"_jobs"]:
		var held: Dictionary = part.get(holder)
		for key: Variant in held.keys():
			if String(key).begins_with("%d:" % n):
				held.erase(key)


## A street: a wall with its joints and windows, a figure before it, a sky and one lamp far too bright. The joints are what a real
## wall has: with bare grey fields it would be right to call it no picture.
static func _street(wall: float, figure: float, sky: float) -> Image:
	var image := Image.create(480, 288, false, Image.FORMAT_RGBA8)
	image.fill(Color(wall, wall, wall))
	var joint := Color(wall * 0.75, wall * 0.75, wall * 0.75)
	for y in range(0, 288, 8):
		image.fill_rect(Rect2i(0, y, 480, 2), joint)
		for x in range((y / 8 % 2) * 8, 480, 16):
			image.fill_rect(Rect2i(x, y, 2, 8), joint)
	for x in range(0, 480, 24):
		image.fill_rect(Rect2i(x, 40 + (x % 7) * 9, 12, 16), Color(wall * 1.6, wall * 1.6, wall * 1.6))
	image.fill_rect(Rect2i(0, 0, 480, 30), Color(sky, sky, sky))
	image.fill_rect(Rect2i(200, 130, 44, 120), Color(figure, figure, figure))
	image.fill_rect(Rect2i(400, 60, 20, 20), Color(1, 1, 1))
	return image


## Mean paper (0 ink, 1 paper) of a part of the printed picture.
static func _mean(ink: PackedByteArray, w: int, area: Rect2i) -> float:
	var sum := 0.0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			sum += ink[y * w + x]
	return sum / 255.0 / maxf(1.0, area.get_area())


func _check_ink() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/herald_camera.gd is not there"], "")
	var bad: Array = []
	var told: Array = []
	for c: Array in [["night", 0.05, 0.12, 0.02], ["midday", 0.3, 0.12, 0.95]]:
		var image := _street(c[1], c[2], c[3])
		var made: Dictionary = part.call(&"develop", image.get_data(), 480, 288, 9, "clear")
		if not bool(made["ok"]):
			bad.append("%s was refused: %s" % [c[0], made.get("why", "")])
			continue
		var ink: PackedByteArray = made["ink"]
		var middle := 0
		var black := 0
		var cells := 0
		for y in range(0, 288 - 18, 18):   # by cells of four dots: what the eye sees
			for x in range(0, 480 - 18, 18):
				var tone := _mean(ink, 480, Rect2i(x, y, 18, 18))
				cells += 1
				middle += 1 if tone > 0.2 and tone < 0.8 else 0
				black += 1 if tone < 0.1 else 0
		var figure := _mean(ink, 480, Rect2i(206, 140, 32, 100))
		var wall := (_mean(ink, 480, Rect2i(150, 140, 32, 100)) + _mean(ink, 480, Rect2i(262, 140, 32, 100))) / 2.0
		told.append("%s: %d%% middle tones, %d%% black, figure %.2f on %.2f" % [c[0], middle * 100 / cells, black * 100 / cells, figure, wall])
		if middle < cells * 0.4 or black > cells * 0.3:
			bad.append("%s prints too dark or too hard" % c[0])
		if absf(figure - wall) < 0.08:
			bad.append("%s: the figure can't be told from the wall" % c[0])
	var dark := Image.create(480, 288, false, Image.FORMAT_RGBA8)
	dark.fill(Color(0.03, 0.03, 0.03))
	if bool(part.call(&"develop", dark.get_data(), 480, 288, 9, "clear")["ok"]):
		bad.append("a black frame was taken as a picture")
	return _done(bad + (told if not bad.is_empty() else []), "; ".join(PackedStringArray(told)))


func _check_fetch() -> Dictionary:
	var part := _part()
	var views: Dictionary = get_parent().get(&"views")
	var box: Variant = views.get("photo_box")
	if part == null or not box is Node:
		return _done(["parts/herald_camera.gd or parts/photo_box.gd is not there"], "")
	if not net.feature_on("herald_photos"):
		return _skip("herald_photos is off on this server")
	var bad: Array = []
	var shot := "selftest_picture"
	var image := Image.create_from_data(964, 549, false, Image.FORMAT_RGBA8, _picture(964, 549))
	image.convert(Image.FORMAT_RGB8)
	var bytes := image.save_jpg_to_buffer(0.8)
	box.call(&"forget", shot)
	part.call(&"_take", 999997, [_row_of(999997, "", "street:Test")])
	await _until_picture(part, 999997)
	var drawn: Variant = part.call(&"photo_texture", 999997, "999997_test")
	var asked := [0]
	var ask := func() -> void: asked[0] += 1
	box.call(&"want", shot, ask)
	box.call(&"want", shot, ask)
	if int(asked[0]) != 1:
		bad.append("asked %d times for one picture" % asked[0])
	var count := ceili(bytes.size() / 12000.0)
	for i in range(count - 1, -1, -1):   # the last part first
		box.call(&"_on_part", {"id": shot, "i": i, "of": count, "data": bytes.slice(i * 12000, (i + 1) * 12000)})
	if not bool(box.call(&"has", shot)) or box.call(&"bytes", shot) != bytes:
		bad.append("the picture was not kept as it was sent")
	part.call(&"_take", 999997, [_row_of(999997, shot, "street:Test")])
	await _until_picture(part, 999997, drawn)
	if drawn == null or part.call(&"photo_texture", 999997, "999997_test") == drawn:
		bad.append("the picture did not take the drawing's place")
	box.call(&"forget", shot)
	for c: Array in [["selftest_bad_1", 0, 1, "nothing at all ".repeat(20).to_utf8_buffer()], ["selftest_bad_2", 5, 2, bytes.slice(0, 12000)],
			["selftest_bad_3", 0, 0, PackedByteArray()]]:
		box.call(&"want", c[0], ask)
		box.call(&"_on_part", {"id": c[0], "i": c[1], "of": c[2], "data": c[3]})
		if not bool(box.call(&"lost", c[0])) or bool(box.call(&"has", c[0])):
			bad.append("%s was taken" % c[0])
		box.call(&"forget", c[0])
	box.call(&"_on_part", {"id": "selftest_never_asked", "i": 0, "of": 1, "data": bytes})
	if bool(box.call(&"has", "selftest_never_asked")):
		bad.append("a picture nobody asked for was kept")
	_forget(part, 999997)
	return _done(bad, "%d bytes in %d parts" % [bytes.size(), count])


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "data": {}, "detail": detail}
