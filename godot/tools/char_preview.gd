extends SceneTree
## One character alone in plain even light, front and three-quarter, standing or in a clip's pose, then quits.
## For judging bodies, clothes and skin without the valley's sun or the teahouse's dark.
##   Godot --path . --position 6000,4000 -s tools/char_preview.gd -- --key=w2 [--clip=sit] [--out=PATH] [--close]
##   --from=X,Y,Z --at=X,Y,Z puts the camera somewhere of your own (the three stand at x -1.25, 0 and 1.25): a wrist,
##   a hem.  --t=SECONDS takes the pose from that moment of the clip (0.6 otherwise).
var key := "condemned"
var clip := "idle"
var out := "res://screenshots/char_preview.png"
var close := false
var cam_from = null
var cam_at = null
var at_t := 0.6
var frames := 0
var chars := []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--key="): key = a.substr(6)
		if a.begins_with("--clip="): clip = a.substr(7)
		if a.begins_with("--out="): out = a.substr(6)
		if a == "--close": close = true
		if a.begins_with("--from="):
			var f := a.substr(7).split_floats(","); cam_from = Vector3(f[0], f[1], f[2])
		if a.begins_with("--at="):
			var f := a.substr(5).split_floats(","); cam_at = Vector3(f[0], f[1], f[2])
		if a.begins_with("--t="): at_t = float(a.substr(4))
	root.size = Vector2i(1500, 900)
	var w := Node3D.new(); root.add_child(w)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.32, 0.32, 0.34)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.75, 0.75, 0.78); env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	w.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 25, 0); sun.light_energy = 1.6; sun.shadow_enabled = true
	w.add_child(sun)
	var floor_ := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(12, 12); floor_.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.4, 0.4, 0.42); floor_.material_override = fm; w.add_child(floor_)
	Character.load_library()
	# the same man three times: facing you, three-quarter, and from behind
	for i in 3:
		var c := Character.new(); w.add_child(c); c.setup(key)
		c.legs_on = false
		c.position = Vector3((i - 1) * 1.25, 0, 0); c.rotation.y = [0.0, 0.85, PI][i]
		c.play(clip, 0.0); c.anim.seek(at_t, true)
		for m in c.find_children("*", "VisualInstance3D", true, false): (m as VisualInstance3D).layers = 1
		if OS.get_cmdline_user_args().has("--redgarment") and c.garment != null:
			# (to tell the garment from the body under it)
			var red := StandardMaterial3D.new(); red.albedo_color = Color(1, 0, 0); red.cull_mode = BaseMaterial3D.CULL_DISABLED
			c.garment.material_override = red
		chars.append(c)
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam)
	var sitting := clip == "sit"
	if close: cam.look_at_from_position(Vector3(0, 1.35 if not sitting else 1.0, 2.6), Vector3(0, 1.3 if not sitting else 0.95, 0))
	else: cam.look_at_from_position(Vector3(0, 1.15 if not sitting else 0.9, 5.6), Vector3(0, 0.95 if not sitting else 0.7, 0))
	if cam_from != null and cam_at != null: cam.look_at_from_position(cam_from, cam_at)
	cam.make_current()

func _process(_d: float) -> bool:
	frames += 1
	if frames == 40:
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(out) if out.begins_with("res://") else out)
		print("saved ", out)
		quit()
	return false
