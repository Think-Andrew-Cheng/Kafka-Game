extends SceneTree
func _init():
	for n in ["modular_wooden_pier", "WoodenTable_01", "Lantern_01"]:
		var s = load("res://assets/models/%s/%s_1k.gltf" % [n, n]).instantiate()
		get_root().add_child(s)
		var st = [s]
		while st.size():
			var x = st.pop_back()
			if x is MeshInstance3D: print(n, " ", x.name, " ", x.global_transform * x.get_aabb())
			st.append_array(x.get_children())
		s.queue_free()
	quit()
