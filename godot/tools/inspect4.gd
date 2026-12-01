extends SceneTree
func _init():
	for n in ["namaqualand_cliff_02","namaqualand_boulder_03","namaqualand_boulder_04","namaqualand_boulder_06","namaqualand_stones_01","dead_quiver_trunk","dead_quiver_branch_01","cheiridopsis_succulent","othonna_cerarioides","oil_tin","old_military_crate","Lantern_01","WoodenTable_01","folding_wooden_stool","Barrel_02","modular_wooden_pier","wicker_basket_02","metal_jug"]:
		var r = load("res://assets/models/%s/%s_1k.gltf" % [n, n])
		if r == null: print(n, " FAILED"); continue
		var s = r.instantiate()
		var st = [s]; var meshes = []
		var aabb := AABB()
		while st.size():
			var x = st.pop_back()
			if x is MeshInstance3D:
				var a = x.global_transform * x.get_aabb() if x.is_inside_tree() else x.transform * x.get_aabb()
				meshes.append("%s tris~%d" % [x.name, x.mesh.get_faces().size() / 3])
				aabb = a if aabb.size == Vector3.ZERO else aabb.merge(a)
			st.append_array(x.get_children())
		print(n, " size=", aabb.size, " pos=", aabb.position, " ", meshes.slice(0, 6), " n=", meshes.size())
		s.free()
	quit()
