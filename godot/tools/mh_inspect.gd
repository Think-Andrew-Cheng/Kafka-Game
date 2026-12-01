extends SceneTree
func _init():
	for f in ["fbx/face", "fbx/arkit_baked", "cards/Hair_S_Clean", "cards/Mustache_S_Full"]:
		var ps: PackedScene = load("res://assets/metahuman/officer/%s.fbx" % f)
		if ps == null: print("FAILED ", f); continue
		var n = ps.instantiate(); print("=== ", f); _dump(n, 0); n.free()
	quit()
func _dump(n: Node, d: int):
	var s = "  ".repeat(d) + n.name + " (" + n.get_class() + ")"
	if n is Node3D: s += " pos=%s rot=%s scale=%s" % [n.position, n.rotation_degrees, n.scale]
	if n is MeshInstance3D and n.mesh:
		s += " surfaces=%d blend=%d aabb=%s" % [n.mesh.get_surface_count(), n.mesh.get_blend_shape_count(), n.mesh.get_aabb()]
		for i in n.mesh.get_surface_count():
			var m = n.mesh.surface_get_material(i)
			s += "\n" + "  ".repeat(d+1) + "[%d] %s verts=%d" % [i, m.resource_name if m else "null", n.mesh.surface_get_array_len(i)]
	if n is Skeleton3D:
		s += " bones=%d first: %s" % [n.get_bone_count(), str(range(min(12, n.get_bone_count())).map(func(i): return n.get_bone_name(i)))]
		for bn in ["head", "FACIAL_C_FacialRoot", "jaw", "FACIAL_C_Jaw"]:
			var b = n.find_bone(bn)
			if b >= 0: s += "\n  %s global rest %s" % [bn, n.get_bone_global_rest(b).origin]
	if n is AnimationPlayer:
		for lib in n.get_animation_library_list():
			for an in n.get_animation_library(lib).get_animation_list():
				var a = n.get_animation_library(lib).get_animation(an)
				s += "\n   anim '%s/%s' len=%.3f tracks=%d step=%.4f" % [lib, an, a.length, a.get_track_count(), a.step]
	print(s)
	for c in n.get_children(): _dump(c, d+1)
