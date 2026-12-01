extends SceneTree
func _init():
	for k in ["officer", "soldier", "condemned", "townsmen"]:
		var n: Node3D = load("res://assets/garments/%s/scene.gltf" % k).instantiate()
		root.add_child(n)
		print("=== ", k)
		var tot := AABB(); var first := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = mi.global_transform * mi.mesh.get_aabb()
			if first: tot = a; first = false
			else: tot = tot.merge(a)
			var tris := 0
			for s in mi.mesh.get_surface_count(): tris += mi.mesh.surface_get_array_index_len(s) / 3
			print("  ", mi.name, " tris=", tris, " surf=", mi.mesh.get_surface_count(), " aabb=", a, " mats=", range(mi.mesh.get_surface_count()).map(func(s): return mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else "?"))
		print("  TOTAL aabb ", tot)
		n.free()
	quit()
