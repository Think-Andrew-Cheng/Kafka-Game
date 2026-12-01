extends SceneTree
## Keep scalp hair skinned to the head without allocating every facial expression on every hair vertex.
## Original face.res resources remain untouched. Re-run after rebuilding the original MetaHuman assets.
var failures := 0
func _initialize() -> void: run.call_deferred()
func run() -> void:
	for key in ["officer", "soldier", "condemned", "w1", "w2", "w3"]:
		var folder: String = "res://assets/metahuman/" + key + "/"
		var source: ArrayMesh = load(folder + "face.res")
		var face := ArrayMesh.new(); face.blend_shape_mode = source.blend_shape_mode
		var hair := ArrayMesh.new()
		for i in source.get_blend_shape_count(): face.add_blend_shape(source.get_blend_shape_name(i))
		for name in source.get_meta_list(): face.set_meta(name, source.get_meta(name))
		var hair_vertices := 0
		# ArrayMesh exposes its serialized LOD index data through _surfaces in Godot 4.7.
		# Decode with the source index width so rebuilding never discards distance LODs.
		var packed_surfaces: Array = source.get("_surfaces")
		for s in source.get_surface_count():
			var name := source.surface_get_name(s)
			var static_hair := name.begins_with("cards_Hair_")
			var target: ArrayMesh = hair if static_hair else face
			var shapes: Array = [] if static_hair else source.surface_get_blend_shape_arrays(s)
			var packed: Dictionary = packed_surfaces[s]
			var packed_lods: Array = packed.get("lods", [])
			var lods := {}
			var stride: int = packed.index_data.size() / maxi(packed.index_count, 1)
			for l in range(0, packed_lods.size(), 2):
				var bytes: PackedByteArray = packed_lods[l + 1]
				var indices := PackedInt32Array(); indices.resize(bytes.size() / stride)
				for i in indices.size(): indices[i] = bytes.decode_u16(i * stride) if stride == 2 else bytes.decode_u32(i * stride)
				lods[packed_lods[l]] = indices
			target.add_surface_from_arrays(source.surface_get_primitive_type(s), source.surface_get_arrays(s), shapes, lods, source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			var out := target.get_surface_count() - 1
			target.surface_set_name(out, name)
			target.surface_set_material(out, source.surface_get_material(s))
			if static_hair: hair_vertices += source.surface_get_array_len(s)
		face.set_meta("performance_source_sha256", FileAccess.get_sha256(folder + "face.res"))
		face.set_meta("performance_static_hair_vertices", hair_vertices)
		if hair_vertices == 0:
			print("UNCHANGED ", key, " has no separate scalp-hair surface"); continue
		var a := ResourceSaver.save(face, folder + "face_runtime.res", ResourceSaver.FLAG_COMPRESS)
		var b := ResourceSaver.save(hair, folder + "hair_runtime.res", ResourceSaver.FLAG_COMPRESS)
		if a != OK or b != OK: failures += 1; push_error("Failed saving " + key)
		print("BAKED ", key, " static hair vertices=", hair_vertices, " facial shapes=", face.get_blend_shape_count(), " facial surfaces=", face.get_surface_count(), " hair surfaces=", hair.get_surface_count())
		await process_frame
	print("HEAD BAKE: ", failures, " failures")
	quit(1 if failures else 0)
