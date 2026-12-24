extends RefCounted
## Reads the points of one of the game's own meshes from the game's files, without asking the graphics card: asking it
## (surface_get_arrays) makes the whole game wait for it several times per mesh, about 0.1 s each time. This is plain
## arithmetic, so it runs beside the game in a worker thread. It only reads the game's files, and keeps the result in memory. MIT License,
## Copyright (c) 2026 Rekington.
##
## The game's models are packed scenes (Godot 4.7 binary resources): blocks pressed with Zstandard, then a header, a
## table of names, a list of parts, and the parts. Only a mesh's `_surfaces` is taken. Anything that isn't as expected
## gives {} and the caller leaves the game's mesh alone. docs/female_fit.md

const FORMAT_CLOTH := 0x1C17   # points, normals, tangents, UV, bones, weights, index
const FORMAT_BODY := 0x1C1F    # the same with colours
const FORMAT_BITS := 0x7FFFFFFF
const MOST_POINTS := 20000


## The surfaces of the mesh in a model file ("res://....glb", or a mesh's resource_path): [{name, arrays, lods}], [] when
## it can't be read.
static func surfaces(path: String) -> Array:
	var file := path.get_slice("::", 0)
	if file.get_extension() != "scn":
		var info := ConfigFile.new()
		if info.load(file + ".import") != OK:
			return []
		file = String(info.get_value("remap", "path", ""))
	var data := _unpacked(FileAccess.get_file_as_bytes(file))
	if data.is_empty():
		return []
	var out: Array = []
	for row: Variant in _raw(data, path.get_slice("::", 1) if path.contains("::") else ""):
		var one := _surface(row) if row is Dictionary else {}
		if one.is_empty():
			return []
		out.append(one)
	return out


## The file without its packing: "RSCC", the way, the size of a block, the whole size, the pressed size of each block,
## then the blocks.
static func _unpacked(file: PackedByteArray) -> PackedByteArray:
	var none := PackedByteArray()
	if file.size() < 16:
		return none
	var kind := file.slice(0, 4).get_string_from_ascii()
	if kind == "RSRC":
		return file.slice(4)
	if kind != "RSCC" or file.decode_u32(4) != FileAccess.COMPRESSION_ZSTD:
		return none
	var block := file.decode_u32(8)
	var total := file.decode_u32(12)
	if block == 0:
		return none
	var blocks := total / block + 1
	var from := 16 + blocks * 4
	if from > file.size():
		return none
	var out := PackedByteArray()
	for i in blocks:
		var pressed := file.decode_u32(16 + i * 4)
		var want := mini(block, total - i * block)
		if want > 0:
			out.append_array(file.slice(from, from + pressed).decompress(want, FileAccess.COMPRESSION_ZSTD))
		from += pressed
	return out if out.size() == total else none


## `_surfaces` of the mesh called id, or of the only one.
static func _raw(data: PackedByteArray, id: String) -> Array:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	if b.get_u32() != 0 or b.get_u32() != 0:   # big endian, 64 bit numbers
		return []
	b.seek(b.get_position() + 12)              # versions
	_text(b)
	b.seek(b.get_position() + 8)
	var flags := b.get_u32()
	b.seek(b.get_position() + 8)
	if flags & 8:
		_text(b)
	b.seek(b.get_position() + 44)
	var names := PackedStringArray()
	for i in b.get_u32():
		names.append(_text(b))
	for i in b.get_u32():
		_text(b)
		_text(b)
		if flags & 2:
			b.seek(b.get_position() + 8)
	var parts: Array = []
	for i in b.get_u32():
		var part := _text(b)
		parts.append([part.get_slice("://", 1), b.get_u64()])
	for part: Array in parts:
		if id != "" and String(part[0]) != id:
			continue
		b.seek(int(part[1]))
		if _text(b) != "ArrayMesh":
			continue
		for i in b.get_u32():
			var at := b.get_u32()
			if at >= names.size():
				return []
			var called := names[at]
			var bad: Array = []
			var value: Variant = _value(b, bad)
			if not bad.is_empty():
				return []
			if called == "_surfaces":
				return value if value is Array else []
	return []


static func _text(b: StreamPeerBuffer) -> String:
	var length := b.get_u32()
	if length == 0 or length > b.get_available_bytes():
		return ""
	return (b.get_data(length)[1] as PackedByteArray).get_string_from_utf8()


## One value. bad gets an entry when it is of a kind we don't know: nothing after it can be read then.
static func _value(b: StreamPeerBuffer, bad: Array) -> Variant:
	var kind := b.get_u32()
	match kind:
		1:
			return null
		2:
			return b.get_u32() != 0
		3:
			return b.get_32()
		4:
			return b.get_float()
		40:
			return b.get_64()
		41:
			return b.get_double()
		5, 44:
			return _text(b)
		10:
			b.seek(b.get_position() + 8)
			return 0
		12:
			b.seek(b.get_position() + 12)
			return 0
		15:
			b.seek(b.get_position() + 24)
			return 0
		50:
			b.seek(b.get_position() + 16)
			return 0
		24:
			var how := b.get_u32()
			if how == 1:
				_text(b)
				_text(b)
			elif how != 0:
				b.get_u32()
			return null
		26:
			var dict := {}
			for i in b.get_u32() & 0x7FFFFFFF:
				var key: Variant = _value(b, bad)
				if not bad.is_empty():
					return null
				dict[key] = _value(b, bad)
				if not bad.is_empty():
					return null
			return dict
		30:
			var list: Array = []
			for i in b.get_u32() & 0x7FFFFFFF:
				list.append(_value(b, bad))
				if not bad.is_empty():
					return null
			return list
		31:
			var length := b.get_u32()
			var bytes := PackedByteArray()
			if length > b.get_available_bytes():
				bad.append(kind)
				return null
			if length > 0:
				bytes = b.get_data(length)[1]
			b.seek(b.get_position() + (4 - length % 4) % 4)
			return bytes
		34:
			var texts := PackedStringArray()
			for i in b.get_u32():
				texts.append(_text(b))
			return texts
	bad.append(kind)
	return null


## One surface as Mesh.surface_get_arrays gives it.
static func _surface(row: Dictionary) -> Dictionary:
	var count := int(row.get("vertex_count", 0))
	var format := int(row.get("format", 0)) & FORMAT_BITS
	var place: Variant = row.get("vertex_data")
	var skin: Variant = row.get("skin_data")
	var look: Variant = row.get("attribute_data")
	var index: Variant = row.get("index_data")
	if count <= 0 or count > MOST_POINTS or (format != FORMAT_CLOTH and format != FORMAT_BODY) \
			or not place is PackedByteArray or not skin is PackedByteArray or not look is PackedByteArray \
			or not index is PackedByteArray or int(row.get("primitive", 0)) != Mesh.PRIMITIVE_TRIANGLES:
		return {}
	var coloured := format == FORMAT_BODY
	var step := 12 if coloured else 8
	var placed: PackedByteArray = place
	var skinned: PackedByteArray = skin
	var looks: PackedByteArray = look
	if placed.size() != count * 20 or skinned.size() != count * 16 or looks.size() != count * step:
		return {}
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = placed.slice(0, count * 12).to_vector3_array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	normals.resize(count)
	tangents.resize(count * 4)
	uvs.resize(count)
	bones.resize(count * 4)
	weights.resize(count * 4)
	if coloured:
		colours.resize(count)
	for i in count:
		var at := count * 12 + i * 8
		normals[i] = _direction(placed.decode_u16(at) / 65535.0, placed.decode_u16(at + 2) / 65535.0)
		var turn := placed.decode_u16(at + 6) / 65535.0 * 2.0 - 1.0
		var tangent := _direction(placed.decode_u16(at + 4) / 65535.0, absf(turn))
		tangents[i * 4] = tangent.x
		tangents[i * 4 + 1] = tangent.y
		tangents[i * 4 + 2] = tangent.z
		tangents[i * 4 + 3] = 1.0 if turn >= 0.0 else -1.0
		at = i * step
		if coloured:
			colours[i] = Color8(looks[at], looks[at + 1], looks[at + 2], looks[at + 3])
			at += 4
		uvs[i] = Vector2(looks.decode_float(at), looks.decode_float(at + 4))
		at = i * 16
		for k in 4:
			bones[i * 4 + k] = skinned.decode_u16(at + k * 2)
			weights[i * 4 + k] = skinned.decode_u16(at + 8 + k * 2) / 65535.0
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	if coloured:
		arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = _corners(index, count)
	var lods := {}
	var far: Variant = row.get("lods")
	if far is Array:
		for i in range(0, (far as Array).size() - 1, 2):
			if far[i + 1] is PackedByteArray:
				lods[float(far[i])] = _corners(far[i + 1], count)
	return {"name": String(row.get("name", "")), "arrays": arrays, "lods": lods}


static func _corners(bytes: PackedByteArray, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if count > 65535:
		return bytes.to_int32_array()
	out.resize(bytes.size() / 2)
	for i in out.size():
		out[i] = bytes.decode_u16(i * 2)
	return out


## A direction the engine wrote as two numbers from 0 to 1.
static func _direction(a: float, b: float) -> Vector3:
	var x := a * 2.0 - 1.0
	var y := b * 2.0 - 1.0
	var z := 1.0 - absf(x) - absf(y)
	var over := clampf(-z, 0.0, 1.0)
	x += -over if x >= 0.0 else over
	y += -over if y >= 0.0 else over
	return Vector3(x, y, z).normalized()
