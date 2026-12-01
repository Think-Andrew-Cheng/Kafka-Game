extends SceneTree
## Renders the downloaded garments side by side (normalised to 1.8 m), front or side view, then quits.
## Godot --path . -s tools/garment_preview.gd -- [--side] [--out=PATH]
var frames := 0
var out := "res://screenshots/garments.png"
var nodes := []

func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	var w := Node3D.new(); root.add_child(w)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.22, 0.22, 0.24)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.6, 0.6, 0.62); env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	w.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-30, -30, 0); sun.light_energy = 2.0
	w.add_child(sun)
	var keys := ["officer", "soldier", "condemned", "townsmen"]
	for i in keys.size():
		var n: Node3D = load("res://assets/garments/%s/scene.gltf" % keys[i]).instantiate()
		var holder := Node3D.new(); holder.position = Vector3((i - 1.5) * 1.3, 0, 0)
		holder.add_child(n); w.add_child(holder)
		nodes.append([keys[i], holder, n])
	var cam := Camera3D.new(); cam.fov = 35; w.add_child(cam)
	var side := OS.get_cmdline_user_args().has("--side")
	cam.look_at_from_position(Vector3(6.0 if side else 0.0, 1.0, 0.0 if side else 6.0), Vector3(0, 0.9, 0))
	root.size = Vector2i(1600, 800)

func _process(_d):
	frames += 1
	if frames == 2:
		# normalise each to 1.8 m tall standing on the ground, centred
		for e in nodes:
			var holder: Node3D = e[1]; var n: Node3D = e[2]
			var tot := AABB(); var first := true
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var a: AABB = (holder.global_transform.affine_inverse() * mi.global_transform) * mi.mesh.get_aabb()
				tot = a if first else tot.merge(a); first = false
			var s := 1.8 / maxf(tot.size.y, 0.001)
			n.scale *= s
			print(e[0], " raw aabb ", tot, " -> scale ", s)
	if frames == 4:
		for e in nodes:
			var holder: Node3D = e[1]; var n: Node3D = e[2]
			var tot := AABB(); var first := true
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var a: AABB = (holder.global_transform.affine_inverse() * mi.global_transform) * mi.mesh.get_aabb()
				tot = a if first else tot.merge(a); first = false
			n.position -= Vector3(tot.get_center().x, tot.position.y, tot.get_center().z)
	if frames == 20:
		root.get_texture().get_image().save_png(out)
		print("saved ", out)
		quit()
	return false
