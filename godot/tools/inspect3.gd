extends SceneTree
func _init():
	for n in ["namaqualand_boulder_02","namaqualand_boulder_05","namaqualand_cliff_01","namaqualand_rocks_01"]:
		var s = load("res://assets/models/%s/%s_1k.gltf" % [n, n]).instantiate()
		var st = [s]
		while st.size():
			var x = st.pop_back()
			var line = x.name + " " + x.get_class()
			if x is MeshInstance3D: line += " aabb=" + str(x.get_aabb()) + " mat=" + str(x.mesh.surface_get_material(0)) + " xf=" + str(x.transform)
			print(n, ": ", line)
			st.append_array(x.get_children())
		s.free()
	quit()
