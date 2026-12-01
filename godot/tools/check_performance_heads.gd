extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS: ", label)
	else: failures += 1; push_error(label)
func run() -> void:
	for key in ["officer", "soldier", "condemned", "w2", "w3"]:
		var folder: String = "res://assets/metahuman/" + key + "/"
		var original: ArrayMesh = load(folder + "face.res")
		var face: ArrayMesh = load(folder + "face_runtime.res")
		var hair: ArrayMesh = load(folder + "hair_runtime.res")
		var shapes_match := original.get_blend_shape_count() == face.get_blend_shape_count()
		for i in original.get_blend_shape_count(): shapes_match = shapes_match and original.get_blend_shape_name(i) == face.get_blend_shape_name(i)
		var geometry_match := true
		var facial_motion_match := true
		var face_count := 0; var hair_count := 0
		var lods_match := true
		var packed: Array = original.get("_surfaces")
		var packed_face: Array = face.get("_surfaces")
		var packed_hair: Array = hair.get("_surfaces")
		for s in original.get_surface_count():
			var is_hair := original.surface_get_name(s).begins_with("cards_Hair_")
			var target: ArrayMesh = hair if is_hair else face
			var n := hair_count if is_hair else face_count
			var packed_target: Array = packed_hair if is_hair else packed_face
			lods_match = lods_match and packed[s].get("lods", []) == packed_target[n].get("lods", [])
			var a := original.surface_get_arrays(s); var b := target.surface_get_arrays(n)
			geometry_match = geometry_match and original.surface_get_name(s) == target.surface_get_name(n)
			for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				geometry_match = geometry_match and a[slot] == b[slot]
			if is_hair: hair_count += 1
			else:
				var before := original.surface_get_blend_shape_arrays(s)
				var after := target.surface_get_blend_shape_arrays(n)
				for i in before.size(): facial_motion_match = facial_motion_match and before[i][Mesh.ARRAY_VERTEX] == after[i][Mesh.ARRAY_VERTEX]
				face_count += 1
		check(geometry_match, key + " neutral vertices, UVs, triangles and skin weights are unchanged")
		check(lods_match, key + " all distance LOD indices and thresholds are preserved")
		check(shapes_match and facial_motion_match, key + " all 53 facial expressions keep their exact vertex positions")
		check(face.get_meta("keep_bones") == original.get_meta("keep_bones") and face.get_meta("keep_rest") == original.get_meta("keep_rest"), key + " original skeleton binding data is preserved")
		await process_frame
	print("HEAD ASSET CHECK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
