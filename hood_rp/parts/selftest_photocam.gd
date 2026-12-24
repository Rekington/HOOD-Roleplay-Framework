extends Node
## Tester checks for the photo cameras (server modules/photo_cameras.gd, this client's parts/photo_camera.gd and photo_hold.gd,
## the program Camera Link, photo files, letters and pages on HOOD 2000, the staff panel), run by parts/selftest.gd. MIT License,
## Copyright (c) 2026 Rekington. Docs: docs/photo_cameras.md.
##
## Inert for players: it runs only when the game was started with --hood-rp-selftest, or for tools/tester/draw_photo_cameras.gd.
## No photo is taken, sent or kept: the ones on the screens are made up here.
##
## Checks:
##   photocam_engine  photo_cameras_selftest: the server's checks pass on a scratch table and a scratch store.
##   photocam_item    the item has the server's fields, its own picture and a model.
##   photocam_finder  the viewfinder: its frame lies on the screen at every size, count and zoom, the lens sums, gone after.
##   photocam_send    a picture in pieces of the right size and together again; name tags and bubbles are left out, signs stay.
##   photocam_held    a scratch body holds it at the eye: both hands reach it, the model is there.
##   photocam_link    Camera Link: no camera, one in the pockets, connecting, its photos, copy, delete, disconnect.
##   photocam_files   photo files: made for what the server has, renamed, copied, the viewer, the last one deleted is told.
##   photocam_mail    a letter with a photo written and read, Keep Photo and Report Photo.
##   photocam_page    a photo on a web page, one that is gone, Text Only.
##   photocam_staff   the PHOTOS page of the staff panel.
## Every screen is also drawn by show_screen(name): SCREENS.

const CHECKS := ["photocam_engine", "photocam_item", "photocam_finder", "photocam_send", "photocam_held", "photocam_link",
	"photocam_files", "photocam_mail", "photocam_page", "photocam_staff"]
const ENGINE_CHECKS := ["photocam_switch", "photocam_rules", "photocam_pieces", "photocam_clean", "photocam_roll", "photocam_files",
	"photocam_uses", "photocam_stopped"]
## Files these cover besides photo_cameras.gd, for tools/tester/pick_checks.py.
const COVERS := ["photo_camera.gd", "photo_hold.gd", "photo_camera_checks.gd", "camera.gd", "image_viewer.gd", "mail.gd", "web_blocks.gd",
	"os_files.gd", "own_pages.gd", "admin.gd", "admin_actions.gd", "photo_box.gd", "photo_store.gd", "contraband.gd"]
const SCREENS := ["link_none", "link_ready", "link_working", "link_photos", "files", "viewer", "mail_write", "mail_read", "page", "page_form"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 12.0
const PART_META := &"hood_rp_computer_screen"
const CAMERA_META := &"hood_rp_photo_camera"

var hood
var net: Node
var _on := false
var _engine: Array = []
var _asks: Array = []
var _ear := Callable()


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("photo_cameras_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "detail": "not a selftest run", "data": {}}
	if _camera() == null:
		return _done(["parts/photo_camera.gd is not there"], "")
	match check:
		"photocam_engine":
			return await _check_engine()
		"photocam_item":
			return _check_item()
		"photocam_finder":
			return await _check_finder()
		"photocam_send":
			return _check_send()
		"photocam_held":
			return await _check_held()
		"photocam_link":
			return await _on_computer(_check_link, "none, ready, connecting, photos")
		"photocam_files":
			return await _on_computer(_check_files, "made, renamed, shown, deleted")
		"photocam_mail":
			return await _on_computer(_check_mail, "written, read, kept")
		"photocam_page":
			return await _on_computer(_check_page, "a photo, one that is gone, Text Only")
		"photocam_staff":
			return await _check_staff()
	return _done(["no such check"], "")


static func _camera() -> Object:
	return Engine.get_meta(CAMERA_META) if Engine.has_meta(CAMERA_META) else null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("photo_cameras_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Variant in (_engine[since] as Dictionary).get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_item() -> Dictionary:
	var bad: Array = []
	var cam := _camera()
	var table: Dictionary = (cam.get_script() as GDScript).get_script_constant_map()
	var item: Object = ItemDB.get_item(table["ITEM_ID"])
	if item == null:
		return _done(["the item is not registered"], "")
	var fields: Dictionary = table["ITEM_FIELDS"]
	if String(item.get(&"display_name")) != String(fields["display_name"]) or int(item.get(&"max_stack")) != 1 or bool(item.get(&"illegal")):
		bad.append("the item is %s, %d to a slot" % [item.get(&"display_name"), int(item.get(&"max_stack"))])
	var picture := (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("assets/items/%s.png" % table["ITEM_ID"])
	if not FileAccess.file_exists(picture) or not item.get(&"icon") is ImageTexture:
		bad.append("the item does not show its picture")
	var model: Node3D = cam.call(&"model_of")
	if model == null:
		bad.append("it has no model")
	else:
		model.free()
	if not (Sfx.get(&"_library") as Dictionary).has(table["SHUTTER"]):
		bad.append("the shutter has no sound")
	return _done(bad, String(fields["display_name"]))


func _check_finder() -> Dictionary:
	var bad: Array = []
	var cam := _camera()
	var table: Dictionary = (cam.get_script() as GDScript).get_script_constant_map()
	var Finder: GDScript = table["Finder"]
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(1024, 768), Vector2(2560, 1080), Vector2(720, 1280)]:
		var frame: Rect2 = Finder.call(&"frame_of", screen)
		if not Rect2(Vector2.ZERO, screen).encloses(frame) or absf(frame.size.x / frame.size.y - 4.0 / 3.0) > 0.01 or frame.size.y < 200.0:
			bad.append("on %s the picture is %s" % [screen, frame])
	if absf(float(cam.call(&"fov_at", 75.0, 1.0)) - 75.0) > 0.01 or float(cam.call(&"fov_at", 75.0, 2.5)) > 35.0:
		bad.append("zoom 2.5 is %s degrees" % cam.call(&"fov_at", 75.0, 2.5))
	var wide := float(cam.call(&"shot_fov", 75.0, Vector2(1280, 720)))
	if wide < 55.0 or wide > 74.0:
		bad.append("the photo's lens is %.1f degrees behind one of 75" % wide)
	if bool(cam.get(&"up")):
		return _done(bad, "the frame only: a camera is up")
	var finder: Control = cam.call(&"preview_finder", true, 7, 1.5)
	await _frames(3)
	var hint: Control = cam.get(&"_hint")
	for control: Control in [finder, hint]:
		if not control.is_visible_in_tree() or control.size.x < 40.0 or control.size.y < 10.0:
			bad.append("%s has the size %s" % [control.name, control.size])
		elif not control.get_viewport_rect().grow(1.0).encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [control.name, control.get_global_rect()])
	if finder.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		bad.append("it takes the mouse")
	cam.call(&"preview_finder", false)
	if finder.is_visible_in_tree():
		bad.append("it stays on the screen")
	return _done(bad, "the frame at 5 sizes, the lens, the hint")


func _check_send() -> Dictionary:
	var bad: Array = []
	var cam := _camera()
	for size: int in [1, 8000, 8001, 20001]:
		var bytes := PackedByteArray()
		bytes.resize(size)
		bytes.fill(65)
		var whole := PackedByteArray()
		var pieces: Array = cam.call(&"pieces_of", bytes, 5)
		for i: int in pieces.size():
			var piece: PackedByteArray = pieces[i]["data"]
			if int(pieces[i]["i"]) != i or int(pieces[i]["of"]) != pieces.size() or int(pieces[i]["token"]) != 5 or (piece.size() != 8000 and i != pieces.size() - 1):
				bad.append("%d bytes: piece %d is wrong" % [size, i])
			whole.append_array(piece)
		if whole != bytes:
			bad.append("%d bytes come out as %d" % [size, whole.size()])
	if (cam.call(&"pieces_of", PackedByteArray(), 5) as Array).size() != 1:
		bad.append("no picture sends nothing")
	var pressed: PackedByteArray = cam.call(&"pressed", cam.call(&"preview_photo", "check_photo", 5))
	if pressed.size() < 1000 or pressed.size() > 200000:
		bad.append("a picture is %d bytes" % pressed.size())
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var sign_of := Label3D.new()
	var marked := Node3D.new()
	marked.add_to_group(&"hood_rp_photo_hidden")
	var under := MeshInstance3D.new()
	marked.add_child(under)
	var wall := MeshInstance3D.new()
	for row: Array in [[tag, true, "a name tag"], [sign_of, false, "a shop's sign"], [under, true, "a marker"], [wall, false, "a wall"]]:
		if bool(cam.call(&"is_mark", row[0])) != bool(row[1]):
			bad.append("%s is %s the picture" % [row[2], "in" if bool(row[1]) else "not in"])
	for node: Node in [tag, sign_of, marked, wall]:
		node.free()
	return _done(bad, "%d KB for a picture" % (pressed.size() / 1024))


## A body of the game under the map with the camera at its eye; free both nodes. [body, holder] or [].
func scratch_body(at: Vector3) -> Array:
	var scene := load("res://scenes/characters/base_character.tscn") as PackedScene
	if scene == null:
		return []
	var body := scene.instantiate() as Node3D
	get_tree().root.add_child(body)
	body.global_position = at
	await _frames(3)
	var holder: Node = _camera().call(&"preview_on", body)
	return [body, holder]


func _check_held() -> Dictionary:
	var made: Array = await scratch_body(Vector3(0, -400, 0))
	if made.is_empty():
		return {"status": "skip", "detail": "no body to try it with", "data": {}}
	var bad: Array = []
	var holder: Variant = made[1]
	if holder == null:
		bad.append("it cannot be held")
	else:
		await _frames(10)
		if int(holder.poses) == 0:
			bad.append("the arms are never posed")
		elif float(holder.miss) > 0.06:
			bad.append("the hands are %.2f m short of it" % float(holder.miss))
		var model: Node3D = holder.model
		if not model.visible:
			bad.append("the camera is not seen")
		var skeleton := (holder as Node).get_parent() as Skeleton3D
		var head := skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
		var away := model.transform.origin.distance_to(head)
		if away < 0.08 or away > 0.32:
			bad.append("it is %.2f m from the head bone" % away)
	(made[0] as Node).queue_free()
	return _done(bad, "%.3f m short" % (float(holder.miss) if holder != null else 0.0))


# ------------------------------------------------------------------ the computer

static func _part_state(photos := 0) -> Dictionary:
	var files: Array = []
	for i: int in photos:
		files.append({"id": "check_file%d" % i, "at": "4 Dec 1989", "place": ["Midtown", "Eastgate", ""][i % 3]})
	return {"cams": [], "files": files, "files_most": 60, "most": 24}


func _state(cam: Dictionary) -> Dictionary:
	var Other: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	var out: Dictionary = Other.sample()
	out["line"] = {"on": true, "via": "hub", "dial": false, "hub": true, "guest": false, "since": 0, "handle": "dee"}
	out["mail"] = {"new": 0}
	out["cam"] = cam
	return out


func _roll(n: int) -> Array:
	var out: Array = []
	for i: int in n:
		var id := "check_roll%d" % i
		_camera().call(&"preview_photo", id, 40 + i)
		out.append({"id": id, "at": "4 Dec 1989", "place": "Midtown" if i % 2 == 0 else "Eastgate"})
	return out


static func os() -> Object:
	var part: Object = Engine.get_meta(PART_META) if Engine.has_meta(PART_META) else null
	return part.call(&"shell") if part != null else null


func _on_computer(work: Callable, fine: String) -> Dictionary:
	var shell := os()
	if shell == null:
		return _done(["the computers are not loaded"], "")
	if bool(shell.live):
		return {"status": "skip", "detail": "somebody sits at a computer", "data": {}}
	var bad := ""
	for large: bool in [false, true]:
		begin()
		shell.large = large
		if bad == "":
			bad = await work.call(shell)
			if bad != "" and large:
				bad = "Large Text: " + bad
		shell.large = false
		end()
	return _done([] if bad == "" else [bad], fine)


## Listens to what the computer asks, and lets nothing of it go to a server. end() puts it back.
func begin() -> void:
	var shell := os()
	_asks = []
	_ear = func(op: String, data: Dictionary) -> void: _asks.append([op, data])
	shell.connect(&"asked", _ear)
	shell.instant = true
	shell.held = true


func end() -> void:
	var shell := os()
	if bool(shell.live):
		shell.stop()
	shell.disconnect(&"asked", _ear)
	shell.instant = false
	shell.held = false


func _last(op: String) -> Dictionary:
	for i: int in range(_asks.size() - 1, -1, -1):
		if _asks[i][0] == op:
			return _asks[i][1]
	return {}


## Puts one of SCREENS on the computer and gives its window's page, null for the desktop. begin() first.
func show_screen(which: String) -> Control:
	var shell := os()
	for i: int in 4:
		_camera().call(&"preview_photo", "check_file%d" % i, 10 + i)
	var cam := _part_state(4)
	if which.begins_with("link_"):
		if which != "link_none":
			cam["cams"] = [{"slot": 2, "n": 7}]
		if which == "link_working":
			cam["job"] = {"what": "link", "left": 1.5, "seconds": 3.0}
		elif which == "link_photos":
			cam["link"] = {"slot": 2, "photos": _roll(7)}
		shell.start("hearth", _state(cam))
		shell.open_program("camera")
		await _frames(3)
		var link: Control = _page("camera")
		if which == "link_photos" and link != null:
			link.call(&"_pick", "check_roll1")
			link.call(&"_pick", "check_roll2")
			await _frames(2)
		return link
	shell.start("hearth", _state(cam))
	await _frames(2)
	match which:
		"files":
			shell.open_program("filefinder", {"folder": "d"})
			await _frames(3)
			return _page("filefinder")
		"viewer":
			shell.open_file(shell.files.photo_files()[0])
			await _frames(3)
			return _page("image_viewer")
		"mail_write":
			shell.open_program("mail", {"photo": "check_file1", "to": "tone", "subj": "Look at this", "text": "Taken last night, corner of the market."})
		"mail_read":
			shell.open_program("mail")
			await _frames(2)
			_camera().call(&"preview_photo", "check_letter", 77)
			var page: Control = _page("mail")
			page.call(&"data_seen", {"kind": "mail_list", "blocked": [], "rows": [
				{"id": 9, "box": "in", "from": "tone", "to": "dee", "subj": "Look at this", "day": 200, "time": "14:02", "new": true, "desk": false, "photo": true},
				{"id": 8, "box": "in", "from": "tone", "to": "dee", "subj": "Hi", "day": 199, "time": "09:00", "new": false, "desk": false, "photo": false}]})
			shell.result(int(_last("mail_list").get("rq", 0)), true, "")
			page.get(&"_table").row_button(0).pressed.emit()
			page.call(&"data_seen", {"kind": "mail", "id": 9, "text": "Taken last night, corner of the market.", "opens": "", "desk": false, "photo": "check_letter", "photo_off": false})
			shell.result(int(_last("mail_open").get("rq", 0)), true, "")
		"page", "page_form":
			shell.open_program("browser")
			await _frames(2)
			var web: Control = _page("browser")
			web.set(&"_asked_at", -10.0)
			await _frames(2)
			var blocks: Array = [{"b": "look", "look": "harbour", "title": "Dee's corner", "by": "By dee", "rows": [{"b": "text", "text": "Pictures from around the block."},
				{"b": "photo", "id": "check_file0", "text": "Midtown before the rain"}, {"b": "photo", "id": "check_gone", "text": "This one was taken away"}]}]
			if which == "page_form":
				blocks = [{"b": "head", "text": "Your page"}, {"b": "form", "fields": [{"id": "photo", "label": "New photo", "files": true,
					"pick": [["check_file0", "4 Dec 1989, Midtown"], ["check_file1", "4 Dec 1989, Eastgate"]]}, {"id": "text", "label": "Words under it", "most": 60}],
					"do": {"text": "Add Photo", "op": "web_own_block", "data": {"at": "p1", "i": -1, "kind": "photo"}}}]
			var ask := _last("web")
			web.call(&"data_seen", {"kind": "web", "win": ask.get("win"), "addr": ask.get("addr"), "ok": true, "title": "Dee's corner", "blocks": blocks})
			shell.result(int(ask.get("rq", 0)), true, "")
	await _frames(4)
	return _page("mail" if which.begins_with("mail") else "browser")


func _page(program: String) -> Control:
	var all: Array = os().model.of(program)
	return os().model.win(all[-1]).page if not all.is_empty() else null


func _fits() -> String:
	var Other: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	return Other.fits(os().root)


static func _find(from: Node, node_name: String) -> Control:
	return from.find_child(node_name, true, false) as Control


func _check_link(shell: Object) -> String:
	var page: Control = await show_screen("link_none")
	if page == null:
		return "Camera Link does not open"
	var tools: Dictionary = page.get(&"_tools")
	if not tools["Connect"].disabled or _fits() != "":
		return "without a camera it can be connected. " + _fits()
	page = await show_screen("link_ready")
	tools = page.get(&"_tools")
	if tools["Connect"].disabled or _find(page, "Photos").visible or _fits() != "":
		return "a camera in the pockets cannot be connected. " + _fits()
	tools["Connect"].pressed.emit()
	if _last("cam_link").get("slot") != 2 or not tools["Connect"].disabled:
		return "Connect asks %s" % _last("cam_link")
	page = await show_screen("link_working")
	if not _find(page, "Work").is_visible_in_tree() or not page.get(&"_tools")["Connect"].disabled or _fits() != "":
		return "there is no bar while it connects. " + _fits()
	var bar: ProgressBar = page.get(&"_bar")
	if bar.value < 40.0 or bar.value > 90.0:
		return "half done shows %.0f" % bar.value
	page = await show_screen("link_photos")
	tools = page.get(&"_tools")
	var small := _find(page, "Small0")
	if small == null or not small.is_visible_in_tree() or (_find(small, "Face") as TextureRect).texture == null:
		return "the photos do not show"
	if _find(page, "Grid").get_child_count() != 7 or (_find(page, "Large") as TextureRect).texture == null or _fits() != "":
		return "%d small photos for 7. %s" % [_find(page, "Grid").get_child_count(), _fits()]
	if tools["CopytoMyDocuments"].disabled or tools["Connect"].text != "Disconnect":
		return "two photos are picked and nothing can be done"
	tools["CopytoMyDocuments"].pressed.emit()
	if _last("cam_copy").get("ids") != ["check_roll1", "check_roll2"]:
		return "Copy asks %s" % _last("cam_copy")
	shell.result(int(_last("cam_copy")["rq"]), true, "")
	tools["Delete"].pressed.emit()
	await _frames(2)
	if shell.box_up() == null or not _last("cam_del").is_empty():
		return "Delete does not ask first"
	(shell.box_up().find_child("Answer1", true, false) as Button).pressed.emit()
	if _last("cam_del").get("ids") != ["check_roll1", "check_roll2"]:
		return "Delete asks %s" % _last("cam_del")
	shell.result(int(_last("cam_del")["rq"]), true, "")
	tools["Connect"].pressed.emit()
	return "" if not _last("cam_unlink").is_empty() else "Disconnect does nothing"


func _check_files(shell: Object) -> String:
	var page: Control = await show_screen("viewer")
	var files: Object = shell.files
	var all: Array = files.photo_files()
	if all.size() != 4 or page == null:
		return "%d files for 4 photos" % all.size()
	shell.set_state(_state(_part_state(4)))
	if files.photo_files().size() != 4:
		return "the same photos become files twice"
	if (page.get(&"_shows") as TextureRect).texture == null or not page.get(&"_tools")["Report"].visible or page.get(&"_tools")["SetasWallpaper"].visible or _fits() != "":
		return "the viewer shows no photo. " + _fits()
	var first := String(all[0])
	if files.rename(first, "The corner") != "" or files.photo_name(String(files.nodes[first]["text"])) != "The corner":
		return "a photo cannot be renamed"
	page.get(&"_tools")["Report"].pressed.emit()
	await _frames(2)
	if shell.box_up() == null:
		return "Report does not ask first"
	(shell.box_up().find_child("Answer1", true, false) as Button).pressed.emit()
	files.remove(first)
	await _frames(2)
	if not _last("photo_drop").is_empty():
		return "a photo in the Recycle Bin is told as gone"
	var id := String(files.nodes[first]["text"])
	files.empty_bin()
	await _frames(2)
	if _last("photo_drop").get("ids") != [id]:
		return "the last file of a photo is deleted and the server hears %s" % _last("photo_drop")
	shell.set_state(_state(_part_state(4)))
	if files.photo_files().size() != 3:
		return "a deleted photo comes back before the server has answered"
	shell.set_state(_state(_part_state(0)))
	if not files.photo_files().is_empty():
		return "photos staff took away are still there"
	await show_screen("files")
	return _fits()


func _check_mail(shell: Object) -> String:
	var page: Control = await show_screen("mail_write")
	if page == null or not (page.get(&"_pen") as Dictionary).has("photo") or _fits() != "":
		return "a letter takes no photo. " + _fits()
	(_find(page, "Send") as Button).pressed.emit()
	if _last("mail_send").get("photo") != "check_file1" or _last("mail_send").get("to") != "tone":
		return "Send sends %s" % _last("mail_send")
	shell.result(int(_last("mail_send")["rq"]), true, "Sent")
	page = await show_screen("mail_read")
	var photo := page.get(&"_photo") as TextureRect
	if not photo.visible or photo.texture == null or photo.size.x < 100.0 or _fits() != "":
		return "the photo in a letter does not show. " + _fits()
	var keep := _find(page, "KeepPhoto") as Button
	if not keep.is_visible_in_tree() or keep.disabled or not _find(page, "ReportPhoto").is_visible_in_tree():
		return "it cannot be kept or reported"
	keep.pressed.emit()
	if _last("mail_keep").get("id") != 9:
		return "Keep Photo asks %s" % _last("mail_keep")
	shell.result(int(_last("mail_keep")["rq"]), true, "")
	page.call(&"data_seen", {"kind": "mail", "id": 9, "text": "x", "opens": "", "desk": false, "photo": "", "photo_off": true})
	return "" if not photo.visible and page.get(&"_paper").text.contains("gone") else "a photo that was taken away still shows"


func _check_page(shell: Object) -> String:
	var page: Control = await show_screen("page")
	if page == null:
		return "no page"
	var all := page.find_children("Face", "", true, false)
	var face := _find(page, "Face")
	if all.size() < 2 or face == null or face.size.x < 200.0 or face.size.y < 150.0 or _fits() != "":
		return "%d photos on the page. %s" % [all.size(), _fits()]
	(_find(page, "ReportPhoto") as Button).pressed.emit()
	await _frames(2)
	if shell.box_up() == null:
		return "Report photo does not ask first"
	(shell.box_up().find_child("Answer1", true, false) as Button).pressed.emit()
	page = await show_screen("page_form")
	var pick := _find(page, "P_photo") as Button
	if pick == null or not pick.is_visible_in_tree() or pick.text != String(shell.files.photo_name("check_file0")) or _fits() != "":
		return "the page builder names a photo %s. %s" % [pick.text if pick != null else "nothing", _fits()]
	(_find(page, "Act") as Button).pressed.emit()
	await _frames(2)
	return "" if _last("web_own_block").get("photo") == "check_file0" else "Add Photo asks %s" % _last("web_own_block")


# ------------------------------------------------------------------ the staff panel

## Draws the PHOTOS page into `box`; gives what it held before, for staff_back().
func staff_page(panel: Object, box: VBoxContainer) -> Dictionary:
	var held := {}
	for key: StringName in [&"_box", &"_photos", &"_photo", &"_photo_sure", &"page", &"ops", &"_pages_why"]:
		held[key] = panel.get(key)
	_camera().call(&"preview_photo", "check_staff", 91)
	panel.set(&"_box", box)
	panel.set(&"ops", ["players", "photos", "photo_off", "photo_back", "photo_stop", "photo_allow"])
	panel.set(&"page", "photos")
	panel.set(&"_photo", "check_staff")
	panel.set(&"_photo_sure", "")
	panel.set(&"_pages_why", "")
	panel.set(&"_photos", [{"account": "check", "name": "Dana Reyes", "stopped": ""},
		{"id": "check_staff", "at": "4 Dec 1989", "place": "Midtown", "off": false, "kept": true, "reported": true},
		{"id": "check_two", "at": "3 Dec 1989", "place": "Eastgate", "off": true, "kept": true, "reported": false},
		{"id": "check_three", "at": "2 Dec 1989", "place": "", "off": false, "kept": false, "reported": false}])
	panel.call(&"_refresh")
	return held


func staff_back(panel: Object, held: Dictionary) -> void:
	for key: StringName in held:
		panel.set(key, held[key])


func _check_staff() -> Dictionary:
	var panel: Object = Engine.get_meta(&"hood_rp_admin") if Engine.has_meta(&"hood_rp_admin") else null
	if panel == null:
		return _done(["views/admin.gd is not there"], "")
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	get_tree().root.add_child(layer)
	var held := staff_page(panel, box)
	await _frames(3)
	var bad: Array = []
	var words := {}
	for node: Node in box.find_children("*", "Button", true, false):
		var b := node as Button
		words[b.text] = int(words.get(b.text, 0)) + 1
		if b.size.x < 4.0 or b.size.y < 4.0 or not b.is_visible_in_tree():
			bad.append("%s has the size %s" % [b.text, b.size])
	var face := box.find_child("Photo", true, false) as TextureRect
	if face == null or face.texture == null or face.size.y < 100.0:
		bad.append("VIEW shows nothing")
	for want: Array in [[hood.t("VIEW"), 2], [hood.t("TAKE AWAY"), 2], [hood.t("PUT BACK"), 1], [hood.t("STOP THEIR PHOTOS"), 1]]:
		if int(words.get(want[0], 0)) != int(want[1]):
			bad.append("%d buttons %s, not %d" % [int(words.get(want[0], 0)), want[0], int(want[1])])
	staff_back(panel, held)
	layer.queue_free()
	return _done(bad, "%d buttons" % words.size())


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
