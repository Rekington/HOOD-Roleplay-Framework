extends Node
## Tester checks for the Herald's city photos (server modules/herald_photos.gd and data/herald_photo_spots.gd, checks in
## data/herald_photo_checks.gd; client parts/herald_camera.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. The tester is headless, so no
## real picture is made here (HPHOTO hand checks do that); everything else runs on made up data.
##
## Checks:
##   hphoto_engine    herald_photos_selftest: the server's own checks all pass (photo_spots_safe, photo_pick,
##                    photo_fields, photo_private, photo_caption, photo_put, photo_slots, photo_untouched).
##   hphoto_hidden    what a shot hides: our own stand-ins in the hidden group and the tester's own body are collected,
##                    a plain thing is not; hiding moves them to the hidden layer with no shadow, the photo camera leaves
##                    that layer, the insides and first person out and keeps the world's layer; all is given back after.
##   hphoto_same      the same shot and seed developed twice: the same bytes; another seed: other grain; ink on paper.
##   hphoto_band      the shot hour is inside its band on this client as on the server; no shot outside it, and no
##                    picture handed to the sheet before it is made (the plate stays).
##   hphoto_fallback  one tone or no edges is not a picture; a headless or world-less render gives none; the Discord
##                    image is grey, 480 wide, of the slot's shape and small enough.
##   hphoto_cost      one shot every 2 s at most, none in a busy frame or while the paper opens, 8 an edition, the shot
##                    size at most 964 by 549, 14 editions kept.

const CHECKS := ["hphoto_engine", "hphoto_hidden", "hphoto_same", "hphoto_band", "hphoto_fallback", "hphoto_cost"]
const ENGINE_CHECKS := ["photo_spots_safe", "photo_pick", "photo_fields", "photo_private", "photo_caption", "photo_put",
	"photo_slots", "photo_untouched"]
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
	for band: String in ["morning", "day", "evening", "night"]:
		var span: Array = (part.get(&"BAND_HOURS") as Dictionary)[band]
		for seed: int in [0, 1, 499, 999, 123456789]:
			var h := float(part.call(&"shot_hour", band, seed))
			var inside := fposmod(h - float(span[0]), 24.0)
			if inside < 0.5 - 0.001 or inside > float(span[1]) - float(span[0]) - 0.5 + 0.001:
				bad.append("%s seed %d: hour %.2f" % [band, seed, h])
			if not bool(part.call(&"in_light", band, seed, h)) or not bool(part.call(&"in_light", band, seed, h + 0.4)):
				bad.append("%s seed %d: not in light at its hour" % [band, seed])
			if bool(part.call(&"in_light", band, seed, h + 3.0)) or bool(part.call(&"in_light", band, seed, h + 12.0)):
				bad.append("%s seed %d: in light hours off" % [band, seed])
	# the server's formula: night with seed 500 is at 21.5 + 8 * 0.5 = 25.5, so 1.5
	if absf(float(part.call(&"shot_hour", "night", 500)) - 1.5) > 0.001 or absf(float(part.call(&"shot_hour", "morning", 0)) - 6.5) > 0.001:
		bad.append("the shot hour differs from the server's")
	if part.call(&"photo_texture", 999999, "p1") != null:
		bad.append("a picture before it was made")
	return _done(bad, "four bands, five seeds")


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
	var rows := [[10000, 9000, 2.0, 5.0, false, "pace"], [10000, 7999, 2.0, 5.0, false, ""], [10000, 7999, 5.0, 5.0, false, "pace"],
		[10000, 7999, 1.0, 5.0, false, ""], [10000, 0, 2.0, 25.0, false, "busy frame"], [10000, 0, 2.0, 5.0, true, "opening"]]
	for row: Array in rows:
		var why := String(part.call(&"may_shoot", row[0], row[1], row[2], row[3], row[4]))
		if why != String(row[5]):
			bad.append("%s gave '%s'" % [str(row), why])
	if int(part.get(&"PER_EDITION")) != 8 or int(part.get(&"CACHE_KEEP")) != 14:
		bad.append("8 an edition and 14 editions kept")
	for slot: Array in [[642.7, 228.0], [642.7, 366.0], [309.3, 196.0], [642.7, 334.0], [476.0, 228.0]]:
		var size: Vector2i = part.call(&"shot_size", slot)
		if size.x > 964 or size.y > 549 or absf(float(size.x) / size.y - slot[0] / slot[1]) > 0.02:
			bad.append("slot %s gives %s" % [str(slot), str(size)])
	return _done(bad, "pace, frame, opening, sizes")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "data": {}, "detail": detail}
