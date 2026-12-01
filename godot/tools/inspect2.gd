extends SceneTree
func _init():
	for f in ["officer", "condemned", "w2", "a_idle"]:
		var n = load("res://assets/chars/%s.fbx" % f).instantiate()
		var sk: Skeleton3D = n.get_node("Skeleton3D")
		for b in ["Bip01", "Bip01 Pelvis", "Bip01 Head", "Bip01 L Foot", "Bip01 L Hand", "Bip01 LEye"]:
			var i = sk.find_bone(b)
			print(f, " ", b, " rest_global=", sk.get_bone_global_rest(i).origin, " basis=", sk.get_bone_global_rest(i).basis.get_euler())
		for c in sk.get_children():
			if c is MeshInstance3D: print("  mesh ", c.name, " aabb=", c.get_aabb(), " mats:", [c.mesh.surface_get_material(0).resource_name, c.mesh.surface_get_material(c.mesh.get_surface_count()-1).resource_name])
		n.free()
	quit()
