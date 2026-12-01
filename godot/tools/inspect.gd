extends SceneTree
func _init():
	for f in ["officer", "a_idle", "a_walk"]:
		var ps: PackedScene = load("res://assets/chars/%s.fbx" % f)
		if ps == null:
			print("FAILED ", f); continue
		var n = ps.instantiate()
		print("=== ", f)
		_dump(n, 0)
		n.free()
	quit()
func _dump(n: Node, d: int):
	var s = "  ".repeat(d) + n.name + " (" + n.get_class() + ")"
	if n is Node3D: s += " pos=%s scale=%s" % [n.position, n.scale]
	if n is MeshInstance3D and n.mesh:
		s += " surfaces=%d blend=%d" % [n.mesh.get_surface_count(), n.mesh.get_blend_shape_count()]
		for i in n.mesh.get_surface_count():
			var m = n.mesh.surface_get_material(i)
			s += " mat[%d]=%s" % [i, m.resource_name if m else "null"]
		var names = []
		for i in min(n.mesh.get_blend_shape_count(), 400): names.append(n.mesh.get_blend_shape_name(i))
		s += "\n" + "  ".repeat(d+1) + "blends: " + str(names.filter(func(x): return x.contains("AK_") or x.contains("AA_VI")).slice(0, 80))
		s += "\n" + "  ".repeat(d+1) + "skin: " + str(n.skeleton)
	if n is Skeleton3D:
		var b = []
		for i in n.get_bone_count(): b.append(n.get_bone_name(i))
		s += " bones=%d: %s" % [n.get_bone_count(), str(b)]
		var hb = n.find_bone("Bip01_Head")
		if hb >= 0: s += "\n head global rest: %s" % [n.get_bone_global_rest(hb).origin]
	if n is AnimationPlayer:
		for lib in n.get_animation_library_list():
			for an in n.get_animation_library(lib).get_animation_list():
				var a = n.get_animation_library(lib).get_animation(an)
				var tr = []
				for t in min(a.get_track_count(), 6): tr.append(str(a.track_get_path(t)) + ":" + str(a.track_get_type(t)))
				s += "\n   anim '%s/%s' len=%.2f tracks=%d %s" % [lib, an, a.length, a.get_track_count(), str(tr)]
	print(s)
	for c in n.get_children(): _dump(c, d+1)
