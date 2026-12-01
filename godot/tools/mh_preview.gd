extends SceneTree
## Renders the baked MetaHuman head with a few expressions to a PNG, then quits.
## Godot --path . -s tools/mh_preview.gd -- --out=PATH [--back]

const SETS := [{}, {"AK_44_MouthSmileLeft": 0.66, "AK_45_MouthSmileRight": 0.66, "AK_07_CheekSquintLeft": 0.26, "AK_08_CheekSquintRight": 0.26, "AK_03_BrowInnerUp": 0.2, "AK_28_MouthDimpleLeft": 0.16, "AK_29_MouthDimpleRight": 0.16},
	{"AK_44_MouthSmileLeft": 1.0, "AK_45_MouthSmileRight": 1.0, "AK_07_CheekSquintLeft": 0.45, "AK_08_CheekSquintRight": 0.45, "AK_03_BrowInnerUp": 0.3, "AK_28_MouthDimpleLeft": 0.3, "AK_29_MouthDimpleRight": 0.3},
	{"AK_44_MouthSmileLeft": 1.0, "AK_45_MouthSmileRight": 1.0, "AK_07_CheekSquintLeft": 0.5, "AK_08_CheekSquintRight": 0.5, "AK_03_BrowInnerUp": 0.35, "AK_04_BrowOuterUpLeft": 0.2, "AK_05_BrowOuterUpRight": 0.2, "AK_48_MouthUpperUpLeft": 0.25, "AK_49_MouthUpperUpRight": 0.25, "AK_25_JawOpen": 0.08}]
var frames := 0
var out := "res://screenshots/mh_preview.png"
var key := "officer"

func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--key="): key = a.substr(6)
	var back := OS.get_cmdline_user_args().has("--back")
	var w := Node3D.new(); root.add_child(w)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.08, 0.08, 0.09)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.5, 0.5, 0.55); env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	w.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-25, -35 + (180 if back else 0), 0); sun.light_energy = 2.2; sun.shadow_enabled = true
	w.add_child(sun)
	var mesh := MHHead.mesh(key)
	print("surfaces: ", range(mesh.get_surface_count()).map(func(i): return mesh.surface_get_name(i)), " shapes ", mesh.get_blend_shape_count())
	for i in SETS.size():
		var mi := MHHead.instance(key)
		mi.rotation_degrees = Vector3(-90, 0, 0)
		mi.position = Vector3((i - 1.5) * 0.36, 0, 0)
		for k in SETS[i]:
			var bi := mi.find_blend_shape_by_name(k)
			if bi >= 0: mi.set_blend_shape_value(bi, SETS[i][k])
			else: print("missing ", k)
		w.add_child(mi)
	var cam := Camera3D.new(); cam.fov = 30
	w.add_child(cam)
	var close := OS.get_cmdline_user_args().has("--close")
	if close:
		cam.fov = 14; cam.look_at_from_position(Vector3(-0.54 + 0.12, 1.67, 0.75), Vector3(-0.54, 1.64, 0))
	else:
		cam.look_at_from_position(Vector3(0, 1.6, 2.0 * (-1 if back else 1)), Vector3(0, 1.6, 0))
	root.size = Vector2i(1600, 600)

func _process(_d):
	frames += 1
	if frames == 30:
		root.get_texture().get_image().save_png(out)
		print("saved ", out)
		quit()
	return false
