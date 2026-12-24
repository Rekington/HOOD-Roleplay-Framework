extends Node
## Tester checks for women's clothes in a woman's cut: parts/female_fit.gd, female_fit.gd, patches/female_fit.gd. Run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. docs/female_fit.md
##
## Checks (CHECKS). They turn the cut on for themselves, so they run whatever the server's switch says:
##   femalefit_cut    the game calls our patch; a woman in every top and trousers gets a copy with the game's points first
##                    (same bones, weights, UVs, moved no more than MOST_MOVED), sound new ones between them, and the
##                    game's materials; the second time the same copy;
##                    nine of ten copies cost the main thread under MOST_MS. It reports reading, cutting, building.
##   femalefit_body   a woman dressed by the game's own set_worn_pieces wears the copies and has bare arms in a short
##                    sleeve; undressed, or with the switch off, she has the game's body and meshes back.
##   femalefit_men    a man in every top and trousers wears the game's own meshes, but for the trench coat's collar.

const CHECKS := ["femalefit_cut", "femalefit_body", "femalefit_men"]
const MOST_MOVED := 0.12     # metres
const MOST_MS := 5.0
const PATIENCE := 10.0        # seconds for the copies one check asks for

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	var fit := get_parent().views.get("female_fit") as Node
	if fit == null:
		return _done(["parts/female_fit.gd is not there"], "")
	var out: Dictionary = {}
	fit.forced = 1
	match check:
		"femalefit_cut":
			out = await _check_cut(fit)
		"femalefit_body":
			out = await _check_body(fit)
		"femalefit_men":
			out = await _check_men(fit)
		_:
			out = _done(["no female fit check named " + check], "")
	fit.forced = 0
	return out


func _garments() -> Array[String]:
	var out: Array[String] = []
	for tab: StringName in [&"body", &"pants"]:
		for id: StringName in ClothingCatalog.ids_for(tab):
			out.append(String(id))
	return out


## Waits until every copy asked for is there. False when it takes too long.
func _made(fit: Node) -> bool:
	var until := Time.get_ticks_msec() + int(PATIENCE * 1000.0)
	while not fit.ready_now():
		if Time.get_ticks_msec() > until:
			return false
		await get_tree().process_frame
	return true


func _check_cut(fit: Node) -> Dictionary:
	var bad: Array = []
	var ids := _garments()
	var body := _body(CharacterLook.FEMALE_MODEL_PATH)
	await get_tree().process_frame
	var calls := int(fit.calls)
	body.set_worn_pieces(ClothingCatalog.worn_pieces("a:tee_wave"))
	if int(fit.calls) == calls:
		body.queue_free()
		return _done(["the game does not call our patch: patches/female_fit.gd is not in character_visual.gd"], "")
	for id: String in ids:
		var rules: Dictionary = fit.Cut.rules_of(id)
		if rules.is_empty():
			bad.append("%s has no kind" % id)
			continue
		for boots: bool in ([false, true] if String(rules.get("length", "")) == "long" else [false]):
			var worn := "a:%s%s" % [id, ",c:boots_black" if boots else ""]
			body.set_worn_pieces(ClothingCatalog.worn_pieces(worn))
			if not await _made(fit):
				bad.append("%s was not ready in %d s" % [id, int(PATIENCE)])
				continue
			var cloth := _garment_on(body)
			if cloth == null or not cloth.mesh.has_meta(fit.SOURCE):
				bad.append("%s was not cut" % id)
				continue
			var ours := cloth.mesh as ArrayMesh
			var why := _differs(ours.get_meta(fit.SOURCE) as ArrayMesh, ours)
			if why != "":
				bad.append("%s: %s" % [id, why])
			body.set_worn_pieces(ClothingCatalog.worn_pieces(worn))
			var again := _garment_on(body)
			if again == null or again.mesh != ours:
				bad.append("%s was not there at once the second time" % id)
	body.queue_free()
	var main: Array = []
	for row: Dictionary in fit.took:
		main.append(float(row["prepare"]))
		main.append(float(row["build"]))
	main.sort()
	if main.is_empty():
		bad.append("no copy was made")
	elif float(main[main.size() * 9 / 10]) > MOST_MS:
		bad.append("one in ten steps took the main thread over %.1f ms" % float(main[main.size() * 9 / 10]))
	var said := String(fit.times())
	return _done(bad, "%d garments cut; %s" % [ids.size(), said], said)


## "" when ours is the game's mesh with its points moved and new ones after them.
func _differs(game: ArrayMesh, ours: ArrayMesh) -> String:
	if game.get_surface_count() != ours.get_surface_count():
		return "%d surfaces, not %d" % [ours.get_surface_count(), game.get_surface_count()]
	var moved := 0.0
	for s in game.get_surface_count():
		var a := game.surface_get_arrays(s)
		var b := ours.surface_get_arrays(s)
		var from: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var to: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
		if to.size() < from.size():
			return "%d points, fewer than the game's %d" % [to.size(), from.size()]
		var bones: PackedInt32Array = b[Mesh.ARRAY_BONES]
		if bones.slice(0, (a[Mesh.ARRAY_BONES] as PackedInt32Array).size()) != a[Mesh.ARRAY_BONES]:
			return "other bones"
		var tris: PackedInt32Array = b[Mesh.ARRAY_INDEX]
		if tris.size() < (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() or tris.size() % 3 != 0:
			return "triangles are missing"
		for i: int in tris:
			if i < 0 or i >= to.size():
				return "a triangle has no point %d" % i
		var game_uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv: PackedVector2Array = b[Mesh.ARRAY_TEX_UV]
		var game_weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		if game.surface_get_material(s) != ours.surface_get_material(s):
			return "another material"
		var weights: PackedFloat32Array = b[Mesh.ARRAY_WEIGHTS]
		var per := weights.size() / maxi(1, to.size())
		for i in to.size():
			if not to[i].is_finite():
				return "a point is nowhere"
			if i < from.size():
				moved = maxf(moved, from[i].distance_to(to[i]))
				if uv[i].distance_to(game_uv[i]) > 0.001:
					return "the picture is shifted at point %d" % i
			var sum := 0.0
			for k in per:
				sum += weights[i * per + k]
				if i < from.size() and absf(weights[i * per + k] - game_weights[i * per + k]) > 0.01:
					return "other weights at point %d" % i
			if absf(sum - 1.0) > 0.02:
				return "the weights of point %d are %.2f together" % [i, sum]
	if moved < 0.002:
		return "nothing moved"
	if moved > MOST_MOVED:
		return "a point moved %.3f m" % moved
	return ""


func _body(model: String) -> CharacterVisual:
	var body := CharacterVisual.new()
	body.set_model_path(model)
	body.position = Vector3(0, -500, 0)
	add_child(body)
	body.set_look({"body": CharacterLook.body_of_model(model)})
	return body


func _worn(body: CharacterVisual, slot: String) -> MeshInstance3D:
	var held: Variant = body._worn_nodes.get(StringName(slot))
	return held as MeshInstance3D if is_instance_valid(held) else null


func _garment_on(body: CharacterVisual) -> MeshInstance3D:
	var top := _worn(body, "2")
	return top if top != null else _worn(body, "3")


func _check_body(fit: Node) -> Dictionary:
	var bad: Array = []
	var body := _body(CharacterLook.FEMALE_MODEL_PATH)
	await get_tree().process_frame
	var own := body.mesh.mesh
	var surfaces := own.get_surface_count()
	body.set_worn_pieces(ClothingCatalog.worn_pieces("a:tee_wave,b:jeans_dark,c:boots_black"))
	if not await _made(fit):
		bad.append("her copies were not ready in %d s" % int(PATIENCE))
	for slot: String in ["2", "3"]:
		var cloth := _worn(body, slot)
		if cloth == null or not cloth.mesh.has_meta(fit.SOURCE):
			bad.append("slot %s is not cut for her" % slot)
	if body.mesh.mesh == own or body.mesh.mesh.get_surface_count() != surfaces + 1:
		bad.append("no bare arms under a short sleeve")
	elif body.mesh.get_surface_override_material(surfaces) == null:
		bad.append("the bare arms have no skin")
	body.set_look({"body": "female", "skin": 0.4})
	if body.mesh.mesh == own:
		bad.append("a new look put the painted sleeves back")
	body.set_worn_pieces(ClothingCatalog.worn_pieces("a:tee_wave"))
	if not await _made(fit):
		bad.append("the copy for a top alone was not ready")
	body.set_worn_pieces([])
	if body.mesh.mesh != own:
		bad.append("undressed she has not her own body back")
	fit.forced = -1
	body.set_worn_pieces(ClothingCatalog.worn_pieces("a:tee_wave,b:jeans_dark"))
	var again := _worn(body, "2")
	if body.mesh.mesh != own or again == null or again.mesh.has_meta(fit.SOURCE):
		bad.append("switched off she is not as the game draws her")
	body.queue_free()
	return _done(bad, "dressed, a new look, undressed and switched off are all right")


func _check_men(fit: Node) -> Dictionary:
	var bad: Array = []
	var body := _body(CharacterLook.MODEL_PATH)
	await get_tree().process_frame
	var own := body.mesh.mesh
	for id: String in _garments():
		body.set_worn_pieces(ClothingCatalog.worn_pieces("a:" + id))
		if not await _made(fit):
			bad.append("%s was not ready" % id)
		var cloth := _garment_on(body)
		if cloth == null:
			bad.append("%s was not put on" % id)
		elif cloth.mesh.has_meta(fit.SOURCE) != fit.Cut.MALE_COLLARS.has(id):
			bad.append("%s on a man is wrong" % id)
		if body.mesh.mesh != own:
			bad.append("%s changed his body" % id)
	body.queue_free()
	return _done(bad, "%d garments on a man are the game's own, but for %s" % [_garments().size(),
		", ".join(PackedStringArray(fit.Cut.MALE_COLLARS))])


func _done(bad: Array, good: String, also := "") -> Dictionary:
	if bad.is_empty():
		return {"status": "pass", "detail": good, "data": {}}
	return {"status": "fail", "detail": "; ".join(PackedStringArray(bad.slice(0, 6) + ([also] if also != "" else []))),
		"data": {"bad": bad}}
