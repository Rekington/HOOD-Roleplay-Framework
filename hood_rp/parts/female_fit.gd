extends Node
## Women's clothes in a woman's cut (docs/female_fit.md). Client only, drawing only: nothing about it is sent, and a player
## without it sees the game's own cut. MIT License, Copyright (c) 2026 Rekington.
##
## The game mounts a worn garment on a body in CharacterVisual._rebuild_worn and ends in _apply_tuck, for every body it
## draws: players, your own body, the character creator, contact pictures, the ID card, shops, NPCs. Our patch of
## _apply_tuck (patches/female_fit.gd) calls fit() there. When every copy this outfit needs is there, it swaps them in at
## once. When one is missing she keeps the game's cut, the copy is made, and everybody waiting for it is fitted then.
##
## A copy is made when somebody first wears the garment, once, for everybody. Reading and cutting run in a worker thread
## (../mesh_read.gd, ../female_fit.gd); only building the mesh is left for the main thread, one per frame. With nothing to
## make, nothing runs.
##
## Switch: the server's feature `female_fit`. Off, or on a server without it, everything is the game's.
##
## Game pieces used: CharacterVisual (_installed_path, _worn_pieces, _worn_nodes, skeleton, mesh, set_worn_pieces);
## CharacterLook (_prepared, _head_bind, _face_space, FEMALE_MODEL_PATH, part_for_surface); ItemDB,
## ItemData.armor_scene; ClothingCatalog.ids_for; the game's packed models (../mesh_read.gd).

const MOD := "hood_rp"
const FEATURE := "female_fit"
const META := &"hood_rp_female_fit"
const SOURCE := &"hood_rp_cut_from"     # on a mesh of ours: the game's mesh it was made of
const SLOT_TOP := "2"
const SLOT_LEGS := "3"
const SLOT_BOOTS := "4"

var hood
var net: Node
var Cut: Variant           # ../female_fit.gd: the numbers and the arithmetic
var Reader: Variant        # ../mesh_read.gd
var forced := 0            # tester and tools: 1 on, -1 off, 0 as the server says
var calls := 0             # how often the game asked: 0 with dressed people about means our patch is not in the game
var took: Array = []       # per copy made: {name, read, cut (worker, ms), prepare, build (main thread, ms)}
var _made := {}            # key -> our mesh, or null for one that could not be made
var _jobs := {}            # key -> {job, task, game, prepare}: in a worker now
var _waiting := {}         # body instance id -> WeakRef
var _ids := {}             # armor scene path -> item id
var _was_on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	Cut = load(dir.path_join("female_fit.gd"))
	Reader = load(dir.path_join("mesh_read.gd"))
	Engine.set_meta(META, self)
	set_process(false)
	net.active_changed.connect(func(_on: bool) -> void: _switched.call_deferred())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_switched.call_deferred())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	for job: Dictionary in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(int(job["task"]))
	_jobs.clear()


func on() -> bool:
	if forced != 0:
		return forced > 0
	return net != null and net.feature_on(FEATURE)


## Is every copy that was asked for there. Those who wait are fitted in the same frame as the last one is built.
func ready_now() -> bool:
	return _jobs.is_empty()


## The switch moved: everybody already dressed is dressed again by the game, which calls fit().
func _switched() -> void:
	if on() == _was_on:
		return
	_was_on = on()
	for node: Node in get_tree().root.find_children("*", "CharacterVisual", true, false):
		var body := node as CharacterVisual
		if body != null and body.is_node_ready() and not body._worn_pieces.is_empty():
			body.set_worn_pieces(body._worn_pieces)


## Called by the game (our patch) each time a body has been dressed or its look put on.
func fit(body: CharacterVisual) -> void:
	calls += 1
	if body == null or body.skeleton == null:
		return
	var model := body._installed_path
	var hers := is_hers(model)
	var use := on()
	if not hers and not use:
		return
	var sleeves := ""
	var length := ""
	var ids := {}   # slot -> item id
	for piece: Variant in body._worn_pieces:
		if piece is Dictionary:
			ids[String((piece as Dictionary).get("slot", ""))] = id_of((piece as Dictionary).get("scene"))
	var booted: bool = Cut.TALL_BOOTS.has(String(ids.get(SLOT_BOOTS, "")))
	var swaps: Array = []   # [mesh instance, our mesh]
	var missing := false
	for slot: String in [SLOT_TOP, SLOT_LEGS]:
		var id := String(ids.get(slot, ""))
		var held: Variant = body._worn_nodes.get(StringName(slot))
		if not use or not is_instance_valid(held) or not held is MeshInstance3D:
			continue
		var cloth := held as MeshInstance3D
		var rules: Dictionary = Cut.rules_of(id) if hers else {}
		var collar: Array = Cut.COLLARS.get(id, []) if hers or Cut.MALE_COLLARS.has(id) else []
		if cloth.skin == null or cloth.mesh == null or (rules.is_empty() and collar.is_empty()):
			continue
		var boots: bool = booted and String(rules.get("length", "")) == "long"
		var key := _key(cloth.mesh, model, boots)
		if not _made.has(key):
			_ask_cloth(key, cloth.mesh, cloth.skin, body.skeleton, rules, collar, boots)
			missing = true
		elif _made[key] == null:
			continue   # it could not be made: this one stays the game's, with her body under it as the game has it
		else:
			swaps.append([cloth, _made[key]])
		if slot == SLOT_TOP:
			sleeves = String(rules.get("sleeves", ""))
		elif not rules.is_empty():
			length = "boots" if boots else String(rules.get("length", ""))
	var under: ArrayMesh = null
	if model == CharacterLook.FEMALE_MODEL_PATH and body.mesh != null and body.mesh.mesh is ArrayMesh:
		under = _game_mesh(body.mesh.mesh) as ArrayMesh
		if sleeves != "" or length != "":
			var entry: Variant = _prepared_of(under)
			if entry == null:
				under = null   # before the game put her look on; it calls us again then
				missing = true
			else:
				var key := "body|%s|%s" % [sleeves, length]
				if not _made.has(key):
					missing = _ask_body(key, body, under, sleeves, length) or missing
				elif _made[key] != null:
					under = _made[key]
					_prepare_like(under, entry)
	if missing:
		_waiting[body.get_instance_id()] = weakref(body)
		if body.mesh != null and body.mesh.mesh != null and body.mesh.mesh.has_meta(SOURCE):
			_put_body(body, _game_mesh(body.mesh.mesh) as ArrayMesh)
		return   # all at once, or she would have holes for a moment
	_waiting.erase(body.get_instance_id())
	for swap: Array in swaps:
		if (swap[0] as MeshInstance3D).mesh != swap[1]:
			(swap[0] as MeshInstance3D).mesh = swap[1]
	if under != null and body.mesh.mesh != under:
		_put_body(body, under)


## Is this the game's own female body. Its other women (NPCs) have their body and clothes in one piece: it can't be left
## out under a narrower cut and would come through, so they keep the game's.
static func is_hers(model: String) -> bool:
	return model == CharacterLook.FEMALE_MODEL_PATH


## The item a worn piece's scene belongs to, "" for one that is no top, trousers or shoes of the game.
func id_of(scene: Variant) -> String:
	if not scene is PackedScene:
		return ""
	if _ids.is_empty():
		for tab: StringName in [&"body", &"pants", &"boots"]:
			for id: StringName in ClothingCatalog.ids_for(tab):
				var item := ItemDB.get_item(id)
				if item != null and item.armor_scene != null:
					_ids[item.armor_scene.resource_path] = String(id)
	return String(_ids.get((scene as PackedScene).resource_path, ""))


# ------------------------------------------------------------------ making a copy

static func _game_mesh(mesh: Mesh) -> Mesh:
	return mesh.get_meta(SOURCE) as Mesh if mesh != null and mesh.has_meta(SOURCE) else mesh


static func _key(mesh: Mesh, model: String, boots: bool) -> String:
	return "%s|%s|%s" % [_game_mesh(mesh).resource_path, model, boots]


## What a worker needs to cut one garment. No node and no mesh in it: only values, and scripts of ours.
func cloth_job(mesh: Mesh, skin: Skin, skeleton: Skeleton3D, rules: Dictionary, collar: Array, boots: bool) -> Dictionary:
	var job: Dictionary = Cut.measures(skin, skeleton)
	job.merge({"reader": Reader, "file": _game_mesh(mesh).resource_path, "rules": rules, "collar": collar, "boots": boots})
	return job


func _ask_cloth(key: String, mesh: Mesh, skin: Skin, skeleton: Skeleton3D, rules: Dictionary, collar: Array,
		boots: bool) -> void:
	if _jobs.has(key):
		return
	var from := Time.get_ticks_usec()
	var job := cloth_job(mesh, skin, skeleton, rules, collar, boots)
	_start(key, job, _game_mesh(mesh), from)


## True while it is being made.
func _ask_body(key: String, body: CharacterVisual, base: ArrayMesh, sleeves: String, length: String) -> bool:
	if _jobs.has(key):
		return true
	if body.mesh.skin == null:
		return false
	var from := Time.get_ticks_usec()
	var job: Dictionary = Cut.measures(body.mesh.skin, body.skeleton)
	var custom: Array = []
	for i in base.get_surface_count():
		custom.append(base.surface_get_format(i) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
	job.merge({"reader": Reader, "file": CharacterLook.FEMALE_MODEL_PATH, "sleeves": sleeves, "length": length,
		"head": CharacterLook._head_bind(body.mesh), "custom": custom})
	_start(key, job, base, from)
	return true


func _start(key: String, job: Dictionary, game: Mesh, from: int) -> void:
	# the worker alone touches `job` until its task is done; what the main thread needs lies beside it
	var task := WorkerThreadPool.add_task(Callable(Cut, &"work").bind(job), false, "HOOD RP clothes")
	_jobs[key] = {"job": job, "task": task, "game": game, "prepare": (Time.get_ticks_usec() - from) / 1000.0}
	set_process(true)


## Builds one finished copy per frame, then fits everybody who waits. Off again when there is nothing left.
func _process(_delta: float) -> void:
	var done := ""
	for key: String in _jobs:
		if WorkerThreadPool.is_task_completed(int(_jobs[key]["task"])):
			done = key
			break
	if done == "":
		if _jobs.is_empty():
			set_process(false)
		return
	var row: Dictionary = _jobs[done]
	_jobs.erase(done)
	WorkerThreadPool.wait_for_task_completion(int(row["task"]))
	var job: Dictionary = row["job"]
	var game: Mesh = row["game"]
	var from := Time.get_ticks_usec()
	var ours: ArrayMesh = null
	if not (job.get("surfaces", []) as Array).is_empty():
		ours = Cut.build(job, game)
	if ours != null:
		ours.set_meta(SOURCE, game)
		ours.resource_name = "hood_rp_her_cut"
	else:
		hood.log_error("women's fit: %s could not be read, it stays the game's" % String(job["file"]), MOD)
	_made[done] = ours
	took.append({"name": done, "read": job.get("read_ms", 0.0), "cut": job.get("cut_ms", 0.0), "prepare": row["prepare"],
		"build": (Time.get_ticks_usec() - from) / 1000.0})
	var waiting := _waiting
	_waiting = {}
	for ref: WeakRef in waiting.values():
		var body := ref.get_ref() as CharacterVisual
		if body != null and body.is_inside_tree():
			fit(body)


# ------------------------------------------------------------------ her body

func _put_body(body: CharacterVisual, want: ArrayMesh) -> void:
	var entry: Variant = _prepared_of(want)
	if entry == null:
		return
	body.mesh.mesh = want
	var materials: Array = entry["materials"]
	for i in materials.size():
		body.mesh.set_surface_override_material(i, materials[i])


## The game's CharacterLook keeps a list of the bodies it prepared. Ours is put on it with the same materials, or the game
## would prepare it a second time.
func _prepare_like(ours: ArrayMesh, entry: Dictionary) -> void:
	if CharacterLook._prepared.has(ours):
		return
	var materials: Array = (entry["materials"] as Array).duplicate()
	if ours.get_surface_count() > materials.size():
		for i in materials.size():
			if CharacterLook.part_for_surface(ours.surface_get_name(i)) == CharacterLook.PART_SKIN:
				materials.append(materials[i])   # her bare arms
				break
	CharacterLook._prepared[ours] = {"mesh": ours, "materials": materials}


static func _prepared_of(mesh: ArrayMesh) -> Variant:
	for entry: Variant in CharacterLook._prepared.values():
		if entry is Dictionary and (entry as Dictionary).get("mesh") == mesh:
			return entry
	return null


## Tester: the longest and the middle of each step, in ms.
func times() -> String:
	var out := PackedStringArray()
	for step: String in ["read", "cut", "prepare", "build"]:
		var all: Array = took.map(func(row: Dictionary) -> float: return float(row[step]))
		all.sort()
		if not all.is_empty():
			out.append("%s %.2f, longest %.2f" % [step, all[all.size() / 2], all.back()])
	return "%d copies; half under, ms: %s" % [took.size(), "; ".join(out)]
