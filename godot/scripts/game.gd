extends Node3D
## In the Penal Colony: The Apparatus. Builds the valley, the machine, the colony and the people, then runs the
## first-person walk, the dialogue, the story and its ending. A port of the browser build (penal_game.html).

var atmos: Atmos
var app: Apparatus
var colony: Colony
var ui: GameUI
var audio: GameAudio
var officer: OfficerCtl
var puzzles: Puzzles
var cam: Camera3D
var chars := {}
var t := 0.0
var started := false
var ended := false
var paused := false
const PREF_DEFAULTS := {"quality": 1, "sound": 1, "voice": 1, "fullscreen": 0, "large_text": 0, "steady_camera": 0, "sensitivity": 1}
var preferences := PREF_DEFAULTS.duplicate()
var mouse_sensitivity := 0.0022
var steady_camera := false
var target_key = null
var gaze := Vector3.ZERO
var drawing_tex: Texture2D
var lying: Node3D
var lying_inner: Node3D
var lying_proxy: StaticBody3D
var jacket: Node3D
var marker: MeshInstance3D
var crowd: MultiMeshInstance3D
var crowd_mat: StandardMaterial3D
var vision := 0.0
var vision_want := 0.0
const ChainVisual = preload("res://scripts/chain_visual.gd")
var chain_mesh: ChainVisual
var chain_tick := 0
var dust: GPUParticles3D
var drift: GPUParticles3D
var loose_cogs := []
var trail := []
var harrow_x := 0.0
var harrow_tx := 0.0
var harrow_tz := 0.0
var exit_prompted := false
var shot_path := ""
var shot_frames := 150
var frames := 0
var officer_under: Texture2D
var talk_clip := "talk"
var soldier_idle_t := 8.0
var condemned_idle_t := 12.0
var film: Film             # --film=SCENE: a scene of the showcase video is being played and recorded (film.gd)

var S := {"stage": "arrive", "complicity": 0.0, "inspected": {}, "looked": null, "nodded": null, "wheel": false, "clockStart": 0, "hour": 1, "officerLine": 0, "visits": {}, "calledBack": false, "ending": null, "machine": null, "prepHarrow": null, "prep": {}, "verdict": null, "verdictAsked": false, "townOpen": false, "followers": false, "inBoat": 0.0, "unchained": false, "silentRun": false, "tableMoved": false, "cogFixed": false, "ownT": -1.0, "ownRate": 0.0}
var player := {"pos": Vector3(Terrain.path_x(27.5), 0, 27.5), "yaw": -0.1, "pitch": -0.12, "seated": false, "up": false, "eye": 1.65, "bob": 0.0}
var D := {"active": false, "queue": [], "cur": null, "shown": 0.0, "typing": false, "choosing": false, "done": null, "rate": 48.0}

var COLLIDE := {
	"officer": {"x": 2.45, "z": 1.0, "r": 0.42}, "condemned": {"x": -2.75, "z": 2.15, "r": 0.42}, "soldier": {"x": -3.75, "z": 1.2, "r": 0.42},
	"chair": {"x": 0.4, "z": 4.4, "r": 0.45}, "wheel": {"x": 1.85, "z": 1.0, "r": 0.28}, "oil": {"x": 2.0, "z": -0.25, "r": 0.2}, "battery": {"x": -2.1, "z": -0.6, "r": 0.5}}
var BOXES := [{"x": 0.0, "z": 0.0, "hx": 1.35, "hz": 0.78}, {"x": 0.0, "z": -2.05, "hx": 1.35, "hz": 0.65}, {"x": 0.0, "z": -3.55, "hx": 1.7, "hz": 0.65}]
const RANGE := {"ladder": 3.0, "designer": 7.0, "harrow": 4.5, "bed": 4.0, "chair": 3.0, "officer": 3.8, "condemned": 3.8, "soldier": 3.6, "wheel": 3.0, "oil": 2.6, "battery": 3.0, "pit": 3.5, "lying": 4.0, "jacket": 2.6, "workers": 3.2, "grave": 3.0, "boat": 5.0}
const NAMES := {"officer": "The Officer", "n": ""}
const OBJECTIVES := {
	"arrive": "Walk down into the valley.",
	"descending": "The Officer is coming over to meet you.",
	"greeted": "Sit in the cane chair the Officer set out for you.",
	"seated": "Listen to the Officer.",
	"tourBed": "Inspect the Bed.",
	"tourDesigner": "Look up at the Designer.",
	"tourHarrow": "Inspect the Harrow.",
	"drawings": "Listen to the Officer.",
	"trial": "Listen to the Officer.",
	"prep": "Listen to the Officer.",
	"prepStraps": "Fasten the straps on the Bed: ankles, wrists, neck.",
	"prepChain": "The neck strap has torn. Take the chain from the Soldier.",
	"prepChain2": "Loop the chain through the neck buckle on the Bed.",
	"prepBattery": "The Bed will not start. Open the battery crate.",
	"prepWater": "The third jar is dry. The Soldier has a canteen.",
	"prepClimb": "The Designer has jammed. Climb the ladder to it.",
	"prepGears": "Open the Designer and get the gears turning again.",
	"prepHarrow": "The Harrow has drifted off true. Climb down and steer it onto him with the brass wheel.",
	"begun": "Tell the Officer what you think, sit and watch, or walk back up the path.",
	"ending": "Watch.",
	"town": "Go down to the colony. The Soldier and the condemned man follow you.",
	"teahouse": "Ask the dock workers about the old Commandant.",
	"grave": "Look under the table at the back of the room.",
	"harbour": "Go down to the harbour. The boat waits at the end of the pier.",
	"boat": "",
	"done": "The clock is still running.",
}

# =====================================================================================================
# building
# =====================================================================================================

func _exit_tree() -> void:
	if puzzles: puzzles.shutdown()

func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	Paint.host(self)
	ui = GameUI.new(); add_child(ui)
	for button in ui.title_stack.find_children("*", "BaseButton", true, false): button.disabled = true
	await _loading_step("Preparing the valley…")
	var args := OS.get_cmdline_user_args()
	var cam_spec = null
	var jump := ""
	var hour := -1.0
	_load_preferences()
	var quality := int(preferences.quality)
	for a in args:
		if a.begins_with("--shot="): shot_path = a.substr(7)
		elif a.begins_with("--cam="): cam_spec = Array(a.substr(6).split(",")).map(func(x): return float(x))
		elif a.begins_with("--frames="): shot_frames = int(a.substr(9))
		elif a.begins_with("--stage="): jump = a.substr(8)
		elif a.begins_with("--hour="): hour = float(a.substr(7))
		elif a.begins_with("--quality="): quality = int(a.substr(10))
	atmos = Atmos.new(); add_child(atmos)
	atmos.apply_quality(clampi(quality, 0, 3))
	preferences.quality = atmos.quality
	if hour >= 0: atmos.set_time(hour)
	atmos.sun_set.connect(func(): if started: caption("The sun drops behind the rim of the valley. The slopes go blue, then grey.", 7))
	Terrain.build(self)
	await _loading_step("Preparing the apparatus…")
	app = Apparatus.new(); add_child(app); app.merge_all()
	await _loading_step("Preparing the colony…")
	colony = Colony.new(); add_child(colony)
	await _loading_step("Preparing the soundscape…")
	audio = GameAudio.new(); add_child(audio)
	audio.hum.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	officer = OfficerCtl.new(self)
	puzzles = Puzzles.new(self)
	cam = Camera3D.new(); cam.rotation_order = EULER_ORDER_YXZ
	cam.fov = 62; cam.near = 0.04; cam.far = 1200
	cam.position = Vector3(player.pos.x, Terrain.ground_at(player.pos.x, player.pos.z) + player.eye, player.pos.z)
	cam.rotation = Vector3(player.pitch, player.yaw, 0)
	add_child(cam); cam.make_current()
	_props()
	_particles()
	_post()
	await _loading_step("Preparing the characters…")
	await _build_chars()
	drawing_tex = Paint.texture(Vector2i(1800, 1200), _paint_drawing)
	ui.resume_pressed.connect(_resume_game)
	ui.preference_changed.connect(_change_preference)
	_apply_preferences()
	ui.enter_pressed.connect(begin_game)
	ui.advance.connect(func(): if not D.choosing: next())
	ui.chose.connect(func(i): choose(i))
	ui.drawings_closed.connect(close_drawings)
	ui.puzzle_back_pressed.connect(puzzles.step_back)
	ui.end_stay.connect(func():
		ui.end.visible = false; ended = false; set_stage("done"); _capture(true))
	ui.end_restart.connect(func(): get_tree().reload_current_scene())
	for button in ui.title_stack.find_children("*", "BaseButton", true, false): button.disabled = false
	ui.title_ready()
	set_process(true)
	set_process_unhandled_input(true)
	_update_toggles()
	if cam_spec != null:
		player.pos = Vector3(cam_spec[0], 0, cam_spec[2]); player.yaw = cam_spec[3]; player.pitch = cam_spec[4]
		if cam_spec.size() > 5: player.eye = cam_spec[1]
	if (shot_path != "" or jump != "") and not "--title" in args:
		ui.title.visible = false
		started = true
		_show_hud(shot_path == "")
	if jump != "": _jump(jump)
	if jump != "" and cam_spec != null and cam_spec.size() > 5:
		player.seated = false; player.pos = Vector3(cam_spec[0], 0, cam_spec[2]); player.yaw = cam_spec[3]; player.pitch = cam_spec[4]; player.eye = cam_spec[1]
	if "--autotest" in args: _autotest.call_deferred()
	for a in args:
		if a.begins_with("--expr="): officer.expr = {"name": a.substr(7), "until": 1e9, "after": null}
		if a.begins_with("--pztest="):
			var w := a.substr(9)
			_jump({"straps": "straps", "chain": "straps", "battery": "battery", "gears": "gears", "steer": "steer"}[w])
			get_tree().create_timer(1.2).timeout.connect(func(): puzzles.pztest(w))
		if a == "--greet": get_tree().create_timer(1.0).timeout.connect(func(): greet(); for i in 3: next())
		if a == "--endcard": get_tree().create_timer(1.5).timeout.connect(func(): ui.show_end("The canonical ending", "The Machine Falls Apart", "The Officer lies on the Bed. The Harrow does not write; it stabs. Cogs roll across the sand.", ["You inspected 3 of the 3 parts of the machine.", "You looked closely at the drawings.", "You read the old Commandant's stone."], "Complicity 8", true))
		if a == "--walktest": get_tree().create_timer(1.0).timeout.connect(func(): S.stage = "begun"; officer.follow = null; officer.mode = "stand"; chars.officer.position = Vector3(-0.6, 0, 4.2); officer.go_to(3.2, 4.2))
		if a.begins_with("--advance="):   # testing: press Space every N seconds (answers choices with 1)
			var every := float(a.substr(10))
			var tm := Timer.new(); tm.wait_time = every; tm.autostart = true; add_child(tm)
			tm.timeout.connect(func():
				if D.choosing: choose(0)
				elif D.active: next())
		if a.begins_with("--pose="): get_tree().create_timer(1.0).timeout.connect(func(): officer.set_pose({"arm": a.substr(7), "at": "machine"}))
		if a == "--strip": get_tree().create_timer(1.0).timeout.connect(func(): strip_officer())
		if a == "--striplie": get_tree().create_timer(1.0).timeout.connect(func(): strip_officer(); lay_on_bed(chars.officer))
		if a.begins_with("--chainwraps="):   # testing: show the chain panel part-way through winding
			var wv := float(a.substr(13))
			get_tree().create_timer(1.6).timeout.connect(func():
				puzzles.P().neck = "chain"; puzzles.P().chainWraps = wv; puzzles.sp_sel = "nk"
				if wv >= 2.0: puzzles.P().chainStep = "wound"
				if puzzles.pv: puzzles.pv.refresh())
		for wt in [["--batterytest", "battery", "battery"], ["--steertest", "steer", "steer"]]:   # testing, as --designtest
			if a.begins_with(wt[0]):
				ui.title.visible = false; started = true; _show_hud(false); _jump(wt[1])
				var pre: String = a.substr(wt[0].length() + 1) if a.length() > wt[0].length() else ""
				var kind_: String = wt[2]
				get_tree().create_timer(0.2).timeout.connect(func(): puzzles._work(kind_).selftest(pre))
		if a.begins_with("--gaittest="):   # testing: watch and measure how the characters walk (see gait_test.gd)
			ui.title.visible = false; started = true; _show_hud(false)
			var gt := GaitTest.new(); add_child(gt); gt.start(self, a.substr(11))
		if a.begins_with("--realcheck="):   # testing: real input events through the window (see puzzles.real_check)
			var rc := a.substr(12).split(",")
			ui.title.visible = false; started = true; _jump(rc[0])
			get_tree().create_timer(0.1).timeout.connect(func(): puzzles.real_check(rc[0], rc[1] if rc.size() > 1 else ""))
		if a.begins_with("--designtest"):   # testing: repair the Designer with simulated mouse moves (=PREFIX saves frames)
			ui.title.visible = false; started = true; _show_hud(false); _jump("gears")
			get_tree().create_timer(0.2).timeout.connect(func(): puzzles._designer().selftest(a.substr(13) if a.length() > 13 else ""))
		if a.begins_with("--bedtest"):   # testing: play the strapping on the Bed with simulated mouse moves (=PREFIX saves frames)
			ui.title.visible = false; started = true; _show_hud(false); _jump("straps")
			get_tree().create_timer(1.5).timeout.connect(func():
				puzzles.bed_work = BedWork.new(); puzzles.bed_work.name = "BedWork"; add_child(puzzles.bed_work); puzzles.bed_work.setup(self)
				puzzles.bed_work.selftest(a.substr(10) if a.length() > 10 else ""))
		if a == "--paused": get_tree().create_timer(1.5).timeout.connect(func(): ui.pause.visible = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
		if a.begins_with("--film="):   # one scene of the showcase video, played by itself for --write-movie (see film.gd)
			film = Film.new(); film.name = "Film"; add_child(film); film.start(self, a.substr(7))
		if a.begins_with("--trace="):   # testing: write down everything that moves, frame by frame (see motion_trace.gd)
			var mt: Node = load("res://scripts/motion_trace.gd").new(); mt.name = "MotionTrace"; add_child(mt); mt.start.call_deferred(self, a.substr(8))
		if a == "--talk":
			D.active = true; D.cur = {"who": "officer", "text": "x"}; talk_clip = "talk_excited"

## Let the loading title draw between the expensive world-building stages.
func _loading_step(message: String) -> void:
	ui.enter_btn.text = message
	print("[loading] ", message)
	await get_tree().process_frame
	await get_tree().process_frame

func _props() -> void:
	# the old Commandant's drawing in the Officer's pocket, and his oily rag
	var pm := StandardMaterial3D.new(); pm.albedo_texture = Paint.texture(Vector2i(160, 216), func(n: Node2D):
		n.draw_rect(Rect2(0, 0, 160, 216), Color("#efe6d0"))
		var rng := RandomNumberGenerator.new(); rng.seed = 3
		for i in 70:
			var p := Vector2(10 + rng.randf() * 140, 10 + rng.randf() * 196)
			var pts := PackedVector2Array([p])
			for j in 9:
				p += Vector2((rng.randf() - 0.5) * 26, (rng.randf() - 0.5) * 26); pts.append(p)
			n.draw_polyline(pts, Color(0.16, 0.12, 0.08, 0.55), 1.0, true))
	pm.roughness = 0.9
	officer.papers = U.add(self, U.box(0.2, 0.27, 0.004), pm)
	officer.papers.visible = false
	# a greasy cotton rag: dingy weave with dark machine-oil stains that catch the light
	var rimg := Image.create(256, 256, true, Image.FORMAT_RGBA8)
	var rrough := Image.create(256, 256, true, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new(); fn.seed = 501; fn.frequency = 0.018; fn.fractal_octaves = 4
	for y in 256:
		for x in 256:
			var oil := clampf((fn.get_noise_2d(x, y) - 0.05) * 3.5, 0.0, 1.0)
			var grime := 0.9 + 0.1 * fn.get_noise_2d(x * 3.0 + 99, y * 3.0)
			var c := Color(0.7, 0.66, 0.58).lerp(Color(0.2, 0.15, 0.09), oil) * grime
			rimg.set_pixel(x, y, c)
			var r := lerpf(0.95, 0.35, oil)
			rrough.set_pixel(x, y, Color(r, r, r))
	rimg.generate_mipmaps(); rrough.generate_mipmaps()
	var rm := Mats.std(Color.WHITE, 1.0); rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.albedo_texture = ImageTexture.create_from_image(rimg)
	rm.roughness_texture = ImageTexture.create_from_image(rrough)
	rm.normal_enabled = true; rm.normal_texture = Mats.weave_normal(); rm.uv1_scale = Vector3(6, 6, 1); rm.normal_scale = 0.6
	var pl := PlaneMesh.new(); pl.size = Vector2(0.16, 0.22); pl.subdivide_width = 12; pl.subdivide_depth = 16; pl.orientation = PlaneMesh.FACE_Z
	var arr := pl.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var x := v[i].x; var y := v[i].y; var hang := 0.13 - y
		v[i] = Vector3(x * (1.0 - hang * 0.9), y - 0.12, sin(x * 46 + y * 9) * 0.017 + sin(y * 31 + x * 12) * 0.01 - hang * hang * 0.9)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = null; arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new(); st.create_from(am, 0); st.generate_normals()
	officer.rag = U.add(self, st.commit(), rm)
	officer.rag.visible = false
	# the man on the Bed lies in this frame: face down, head toward the felt stub
	lying = U.grp(self, Vector3(0, 1.13, 0), "Lying"); lying.rotation.y = PI / 2
	lying_inner = U.grp(lying, Vector3(0, 0, -0.92)); lying_inner.rotation.x = PI / 2
	lying_proxy = StaticBody3D.new(); lying_proxy.collision_layer = 0; lying_proxy.set_meta("key", "lying")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(0.6, 0.4, 1.9); cs.shape = bs
	lying_proxy.add_child(cs); lying.add_child(lying_proxy)
	jacket = U.grp(self, Vector3(1.75, 0, 2.05), "Jacket"); jacket.rotation.y = 0.4; jacket.visible = false
	# the objective hint: a small, soft point of light rather than a floating game icon. It shows from a distance
	# and fades away as you approach, where the prompt takes over.
	var dot := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			dot.set_pixel(x, y, Color(1, 1, 1, clampf(pow(1.0 - d, 2.2) + (0.6 if d < 0.12 else 0.0), 0.0, 1.0)))
	dot.generate_mipmaps()
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = ImageTexture.create_from_image(dot); mm.albedo_color = Color(1.0, 0.86, 0.62, 0.0)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.no_depth_test = true; mm.fixed_size = true; mm.render_priority = 10
	var q := QuadMesh.new(); q.size = Vector2(0.035, 0.035)
	marker = U.add(self, q, mm, Vector3.ZERO, false)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	chain_mesh = ChainVisual.new()
	chain_mesh.material_override = Mats.get_mat("iron_plain")
	add_child(chain_mesh)
	# the old days: the slopes crowded with spectators
	crowd_mat = StandardMaterial3D.new(); crowd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crowd_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; crowd_mat.albedo_color = Color(1.0, 0.985, 0.94, 0.0)
	var cap := CapsuleMesh.new(); cap.radius = 0.21; cap.height = 1.22; cap.radial_segments = 8; cap.rings = 2
	var xf := []
	var guard := 0
	U.seed_ = 4242
	while xf.size() < 260 and guard < 6000:
		guard += 1
		var a := U.rnd() * TAU; var r := 10.5 + U.rnd() * 9.0
		var x := cos(a) * r; var z := sin(a) * r
		if z > 6 and absf(x - Terrain.path_x(z)) < 3: continue
		if Vector2(x, z - 2).length() < 6: continue
		var h := Terrain.ground_at(x, z)
		if h > 8.5: continue
		var s := 0.62 if r < 12 else 0.9 + U.rnd() * 0.15
		xf.append(Transform3D(Basis().scaled(Vector3.ONE * s), Vector3(x, h + 0.62 * s, z)))
		xf.append(Transform3D(Basis().scaled(Vector3(0.6, 0.27, 0.6) * s), Vector3(x, h + 1.3 * s, z)))
	crowd = U.multimesh(self, cap, crowd_mat, xf, false)
	crowd.visible = false

var post_mat: ShaderMaterial
func _post() -> void:
	var cl := CanvasLayer.new(); cl.layer = 1; add_child(cl)
	var r := ColorRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new(); post_mat.shader = load("res://shaders/post.gdshader")
	post_mat.set_shader_parameter("noise", Mats.noise(701, 0.05, 2, 256))
	r.material = post_mat
	cl.add_child(r)

func _octa(r: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for i in 4:
		var a: Vector3 = pts[i]; var b: Vector3 = pts[(i + 1) % 4]
		for tip in [Vector3(0, r, 0), Vector3(0, -r, 0)]:
			U.tri(st, a, b, tip, ((a + b + tip) / 3.0).normalized())
	return st.commit()

func _emissive(c: Color, e: float) -> StandardMaterial3D:
	var m := Mats.std(c, 0.4); m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e
	return m

func _particles() -> void:
	# motes of dust hanging in the light, and sand blowing low along the ground in the wind
	var tex := Paint.texture(Vector2i(32, 32), func(n: Node2D):
		for r in range(16, 0, -1):
			n.draw_circle(Vector2(16, 16), r, Color(1, 1, 1, pow(1.0 - r / 16.0, 1.5)))
		, true)
	for spec in [["dust", 700, Vector3(18, 3, 18), 0.05, Color(0.89, 0.81, 0.68, 0.7), 1.5, 12.0], ["drift", 2600, Vector3(15, 0.25, 15), 0.022, Color(0.77, 0.65, 0.49, 0.85), 0.15, 3.0]]:
		var p := GPUParticles3D.new()
		p.amount = spec[1]
		p.lifetime = spec[6]
		p.preprocess = spec[6]
		p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 10, 40))
		p.local_coords = false
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = spec[2]
		pm.gravity = Vector3.ZERO
		if spec[0] == "drift":
			pm.direction = Vector3(0.82, 0.1, 0.57); pm.spread = 15.0
			pm.initial_velocity_min = 0.6; pm.initial_velocity_max = 2.2
			pm.turbulence_enabled = true; pm.turbulence_noise_strength = 0.6; pm.turbulence_noise_scale = 2.0
		else:
			pm.direction = Vector3(0.6, 0.1, 0.4); pm.spread = 180.0
			pm.initial_velocity_min = 0.02; pm.initial_velocity_max = 0.15
			pm.turbulence_enabled = true; pm.turbulence_noise_strength = 0.3; pm.turbulence_noise_scale = 4.0
		pm.scale_min = 0.6; pm.scale_max = 1.4
		var alpha := Gradient.new(); alpha.offsets = PackedFloat32Array([0, 0.15, 0.85, 1]); alpha.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		var at := GradientTexture1D.new(); at.gradient = alpha; pm.color_ramp = at
		p.process_material = pm
		var q := QuadMesh.new(); q.size = Vector2(spec[3], spec[3])
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = tex; m.albedo_color = spec[4]
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX; m.roughness = 1.0
		# motes right in front of the lens read as smudges on it: fade them out up close
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 0.6 if spec[0] == "dust" else 0.3
		m.distance_fade_max_distance = 2.2 if spec[0] == "dust" else 1.0
		q.material = m
		p.draw_pass_1 = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		if spec[0] == "dust": dust = p
		else: drift = p

func _build_chars() -> void:
	Character.load_library()
	for k in ["officer", "soldier", "condemned", "w1", "w2", "w3"]:
		await _loading_step("Preparing the characters… %d / 6" % (chars.size() + 1))
		var c := Character.new(); add_child(c); c.setup(k)
		chars[k] = c
	var O: Character = chars.officer
	var Cn: Character = chars.condemned
	var Sd: Character = chars.soldier
	O.position = Vector3(2.2, 0, 1.0); O.rotation.y = -PI / 2; O.play("idle", 0)
	O.mood = {"smile": 0.32, "squint": 0.18}
	O.modify_cb = officer.pose_modify
	var gold := Mats.get_mat("gold")
	for side in ["L", "R"]:
		# bullion epaulettes, the fringe toward the arm
		var ep := Node3D.new()
		var e := Regalia.epaulette(gold); e.rotation.y = PI / 2 if side == "L" else -PI / 2
		ep.add_child(e)
		ep.scale = Vector3.ONE * 1.15
		# (5.3 cm above the line of the shoulder's joints: the tunic's cloth lies 4.9 to 5.8 cm above it there)
		O.attach("Bip01 %s Clavicle" % side, ep, [0, 0.053, -0.005, 0, -0.22 if side == "L" else 0.22], "Bip01 %s UpperArm" % side, 0.5)
	# two fine ladies' handkerchiefs tucked into his collar, hanging out over the lapels
	for s in [-1, 1]:
		var h := Node3D.new()
		var k := Regalia.kerchief(40 + s, 0.06, 0.07); k.rotation = Vector3(0.2, s * 0.25, s * -0.12)
		h.add_child(k)
		O.attach("Bip01 Neck", h, [s * 0.045, -0.02, 0.105, 0.0, s * 0.35])
	Cn.position = Vector3(-2.75, 0, 2.15); Cn.rotation.y = 0.5; Cn.play("sad", 0)
	Cn.mood = {"browUp": 0.55, "frown": 0.3, "press": 0.15}
	# (round the neck and the shirt's collar, resting on the collar: it was a ring of 7 cm about the neck's joint, which
	# is at the back of the neck, so the throat and the cloth came through the front of it.
	# Then, level under his chin, his jaw went through the front of it whenever he hung his head, which is how he
	# stands. Now it is a bar bent to lie on his shirt's collar all the way round: Regalia.neck_iron.)
	var collar := Node3D.new()
	if Cn.garment != null and Cn.bones.has("Bip01 Neck"):
		var ring := Regalia.neck_iron(Cn.garment.mesh, Cn.skel.get_bone_global_rest(Cn.bones["Bip01 Neck"]).origin, Mats.get_mat("iron"))
		ring.scale = Vector3.ONE * Character.SCALE
		collar.add_child(ring)
		Cn.attach("Bip01 Neck", collar, [0, 0, 0, 0])
	else:
		U.add(collar, U.torus(0.084, 0.011, 10, 32), Mats.get_mat("iron"))
		Cn.attach("Bip01 Neck", collar, [0, 0.018, 0.03, PI / 2])
	Sd.position = Vector3(-3.75, 0, 1.2); Sd.rotation.y = 0.95; Sd.play("breathe", 0)
	Sd.mood = {"blink": 0.32, "press": 0.1}
	var tx := Terrain.tea_x()
	for seat in [["w2", 0.85, -2.4], ["w3", 0.85, 0.0]]:
		var w: Character = chars[seat[0]]
		w.position = Vector3(tx + seat[1], Terrain.TEA_Y, Terrain.TEA_Z + seat[2]); w.rotation.y = PI / 2; w.play("sit", 0)
		w.proxy.set_meta("key", "workers")
	chars.w2.mood = {"press": 0.15}; chars.w3.mood = {"smile": 0.1}
	var bm: Character = chars.w1
	bm.position = Vector3(colony.boat.position.x, colony.boat.position.y - 0.25, 92.65); bm.rotation.y = PI; bm.play("sit", 0); bm.proxy.set_meta("key", "boat")
	# his shirt under the tunic: plain linen (officer_shirt.jpg is the old "under" texture with the uniform details removed)
	officer_under = load("res://assets/chars/officer_shirt.jpg" if ResourceLoader.exists("res://assets/chars/officer_shirt.jpg") else "res://assets/chars/officer_under.jpg")
	for k in chars: chars[k].anim.seek(randf() * 5.0, true)

# =====================================================================================================
# the drawing
# =====================================================================================================

func _ink_pass(n: Node2D, count: int, rng: RandomNumberGenerator) -> void:
	for s in count:
		var p := Vector2(60 + rng.randf() * 780, 60 + rng.randf() * 480)
		var a := rng.randf() * TAU
		var curv := (rng.randf() - 0.5) * 0.5
		var pts := PackedVector2Array([p])
		var steps := int(40 + rng.randf() * 60)
		for i in steps:
			curv = clampf(curv + (rng.randf() - 0.5) * 0.12, -0.35, 0.35); a += curv
			p += Vector2(cos(a), sin(a)) * 6.0
			if p.x < 50 or p.x > 850 or p.y < 50 or p.y > 550: a += PI * 0.6
			pts.append(p)
		n.draw_polyline(pts, Color(0.17, 0.125, 0.086, 0.25 + rng.randf() * 0.45), 0.5 + rng.randf() * 1.3, true)

func _paint_drawing(n: Node2D) -> void:
	n.draw_set_transform(Vector2.ZERO, 0, Vector2(2, 2))
	var rng := RandomNumberGenerator.new(); rng.seed = 1919
	n.draw_rect(Rect2(0, 0, 900, 600), Color("#f1e9d6"))
	for i in 70:
		var c := Vector2(rng.randf() * 900, rng.randf() * 600); var r := 10 + rng.randf() * 60
		for k in 6: n.draw_circle(c, r * (1.0 - k / 6.0), Color(0.59, 0.47, 0.27, 0.012))
	n.draw_rect(Rect2(30, 30, 840, 540), Color(0.17, 0.125, 0.086, 0.5), false, 1.0)
	n.draw_rect(Rect2(38, 38, 824, 524), Color(0.17, 0.125, 0.086, 0.5), false, 1.0)
	_ink_pass(n, 140, rng)
	for i in 19:
		var gx := 450 - 300 + i * 33.0
		var pts := PackedVector2Array([Vector2(gx, 300)])
		var prev := Vector2(gx, 300)
		for j in range(1, 14):
			var ang := rng.randf() * TAU; var r := 6 + rng.randf() * 16
			var ctrl := Vector2(gx + cos(ang) * r * 1.5, 300 + sin(ang) * r * 2)
			var end_ := Vector2(gx + cos(ang) * r, 300 + sin(ang) * r)
			for s in range(1, 7):
				var u := s / 6.0
				pts.append(prev.lerp(ctrl, u).lerp(ctrl.lerp(end_, u), u))
			prev = end_
		n.draw_polyline(pts, Color(0.11, 0.08, 0.055, 0.85), 1.6, true)
	for i in 40: n.draw_circle(Vector2(80 + rng.randf() * 740, 80 + rng.randf() * 440), 1.2 + rng.randf() * 1.8, Color(0.6, 0.17, 0.1, 0.55))
	# things only a close look finds: a note in the margin, a thumbprint, the old Commandant's mark, a castle
	n.draw_set_transform(Vector2(846, 470) * 2, -PI / 2, Vector2(2, 2))
	n.draw_string(Paint.font("serif_italic"), Vector2(0, 0), "Nadeln — drei Striche", HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(0.17, 0.125, 0.086, 0.8))
	n.draw_set_transform(Vector2(120, 548) * 2, 0.4, Vector2(2, 2))
	for k in 9:
		var pts := PackedVector2Array()
		for s in 33: pts.append(Vector2(cos(s / 32.0 * TAU) * (3 + k * 1.1), sin(s / 32.0 * TAU) * (4 + k * 1.4)))
		n.draw_polyline(pts, Color(0.43, 0.24, 0.16, 0.22 - k * 0.018), 0.6, true)
	n.draw_set_transform(Vector2.ZERO, 0, Vector2(2, 2))
	n.draw_string(Paint.font("serif_italic"), Vector2(782, 560), "— d. a. K.", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.17, 0.125, 0.086, 0.7))
	n.draw_set_transform(Vector2(70, 74) * 2, 0, Vector2(2, 2))
	var cc := Color(0.27, 0.22, 0.16, 0.6)
	var hill := PackedVector2Array()
	for s in 21:
		var u := s / 20.0
		hill.append(Vector2(0, 46).lerp(Vector2(28, 18), u).lerp(Vector2(28, 18).lerp(Vector2(56, 22), u), u))
	for s in 21:
		var u := s / 20.0
		hill.append(Vector2(56, 22).lerp(Vector2(76, 24), u).lerp(Vector2(76, 24).lerp(Vector2(92, 46), u), u))
	n.draw_polyline(hill, cc, 0.8, true)
	for tw in [[30, 6, 16], [38, 10, 10], [50, 5, 20], [57, 8, 9]]:
		n.draw_rect(Rect2(tw[0], 22 - tw[2], tw[1], tw[2]), cc, false, 0.8)
		var k := 0
		while k < tw[1]:
			n.draw_rect(Rect2(tw[0] + k, 22 - tw[2] - 1.6, 1, 1.6), cc, false, 0.6); k += 2
	var road := PackedVector2Array()
	for s in 31:
		var u := s / 30.0
		var a := Vector2(4, 80); var b := Vector2(30, 70); var c := Vector2(34, 52); var d := Vector2(48, 40)
		road.append(a.lerp(b, u).lerp(b.lerp(c, u), u).lerp(b.lerp(c, u).lerp(c.lerp(d, u), u), u))
	for s in 21:
		var u := s / 20.0
		var a := Vector2(48, 40); var b := Vector2(54, 36); var c := Vector2(64, 40); var d := Vector2(70, 54)
		road.append(a.lerp(b, u).lerp(b.lerp(c, u), u).lerp(b.lerp(c, u).lerp(c.lerp(d, u), u), u))
	for i in range(0, road.size() - 1, 2): n.draw_line(road[i], road[i + 1], cc, 0.8, true)
	n.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

# =====================================================================================================
# dialogue
# =====================================================================================================

func O_(text: String, pose = null) -> Dictionary: return {"who": "officer", "text": text, "pose": pose}
func N_(text: String, pose = null) -> Dictionary: return {"who": "n", "text": text, "pose": pose}

func say(lines: Array, done = null) -> void:
	D.queue = film.cut(lines) if film else lines.duplicate()
	D.done = done; D.active = true
	ui.show_prompt("")
	next()

func say_p(lines: Array) -> void:
	var flag := [false]
	say(lines, func(): flag[0] = true)
	while not flag[0]: await get_tree().process_frame

func next() -> void:
	if D.typing:
		D.shown = 1e9; return
	if D.choosing: return
	var l = D.queue.pop_front() if not D.queue.is_empty() else null
	while l is Callable:
		l.call()
		l = D.queue.pop_front() if not D.queue.is_empty() else null
	if l == null:
		D.active = false; ui.dlg_hide(); D.cur = null
		audio.stop_voice()
		if officer.pose and not officer.pose.get("keep", false) and officer.pose.get("arm", "") != "pocket": officer.set_pose(null)
		var f = D.done; D.done = null
		if f is Callable: f.call()
		return
	officer.set_pose(l.get("pose", null))
	officer.line_move(l)
	D.cur = l; D.shown = 0.0; D.typing = true
	D.rate = 30.0 if (l.who == "officer" and audio.voice_on) else 48.0
	ui.dlg_show(l.who, NAMES.get(l.who, ""))
	if l.who == "officer":
		talk_clip = _talk_for(l)
		var dur := audio.speak(l.text)
		if dur > 0.0: D.rate = l.text.length() / maxf(0.6, dur - 0.25)
	else:
		audio.stop_voice()

func _talk_for(l: Dictionary) -> String:
	var ex: String = l.pose.get("expr", "") if l.get("pose", null) else ""
	match ex:
		"excited", "rapture", "delighted": return "talk_excited"
		"proud", "stern", "determined", "disdain": return ["talk_proud", "talk_n1"][randi() % 2]
		"sad", "disappointed", "worried": return "talk_sad"
	return ["talk", "talk_n1", "talk_n2", "talk_n3"][randi() % 4]

func talk_anim() -> String: return talk_clip
## the Officer does not stand like a statue between lines: now and then he glances round or shifts his stance
var _idle_pick := {}
func idle_anim(k: String) -> String:
	var st: Dictionary = _idle_pick.get(k, {"clip": "idle", "until": 0.0})
	var now := U.now_ms() / 1000.0
	if now >= st.until:
		var c: Character = chars[k]
		var r := randf()
		if st.clip != "idle" or r < 0.6: st = {"clip": "idle", "until": now + 6.0 + randf() * 6.0}
		else:
			var alt: String = ["idle2", "idle_look", "idle_wait"][randi() % 3]
			var a: Animation = c.anim.get_animation(alt) if c.anim.has_animation(alt) else null
			st = {"clip": alt, "until": now + (a.length if a else 4.0) * 0.95}
		_idle_pick[k] = st
	return st.clip

func finish_typing() -> void:
	D.typing = false
	ui.dlg_text(D.cur.text)
	if D.cur.has("choices"):
		D.choosing = true
		if film: return                        # (the video shows neither the player's answers nor the key hints)
		var names := []
		for c in D.cur.choices: names.append(c.t)
		ui.dlg_set_choices(names)
		_capture(false)
	elif not film: ui.dlg_foot_show()

func choose(i: int) -> void:
	if not D.choosing or i >= D.cur.choices.size(): return
	var c: Dictionary = D.cur.choices[i]
	D.choosing = false
	ui.dlg_set_choices([])
	S.complicity += c.get("c", 0.0)
	if c.has("fx"): c.fx.call()
	if c.has("then"):
		var th: Array = film.cut(c.then) if film else c.then
		D.queue = th + D.queue
	_capture(true)
	next()

func caption(text: String, secs := 6.0) -> void:
	if film and film.is_instruction(text): return
	ui.show_caption(text, secs)

func set_stage(s: String) -> void:
	S.stage = s
	ui.set_objective(OBJECTIVES.get(s, ""))

func wait(ms: int) -> void:
	await get_tree().create_timer(ms / 1000.0).timeout

func flash() -> void:
	ui.flash()

# =====================================================================================================
# the script
# =====================================================================================================

func approach() -> void:
	set_stage("descending")
	officer.mode = "stand"; officer.follow = {"dist": 1.6, "onArrive": greet}
	officer.expr = {"name": "excited", "until": t + 14.0, "after": null}

func greet() -> void:
	officer.mode = "stand"
	set_stage("seated")
	say([
		N_("The Officer turns from his machine, wiping his hands on a rag. His dress uniform, with its epaulettes and braid, is far too heavy for the tropics. Two fine ladies’ handkerchiefs are tucked into his collar.", {"arm": "wipe", "expr": "excited", "dur": 9}),
		O_("It is a remarkable piece of apparatus. You will forgive me. I explain it to so few, these days, that I have learned to begin before I am asked.", {"arm": "point", "at": "machine", "weight": 0.8, "turn": 0.5, "glance": [0.35, 1.9], "expr": "proud", "dur": 12.0}),
		N_("He speaks French. Neither the Soldier nor the condemned man understands a word of it."),
		{"who": "officer", "pose": {"arm": "point", "at": "chair", "expr": "pleased", "dur": 6.4}, "text": "I had a chair brought out for you. You will see everything from there.", "choices": [
			{"t": "“Please — go on.”", "c": 1, "then": [O_("Of course. The chair first. Then the machine. Then, if there is time, the man.", {"expr": "pleased", "dur": 7.0})]},
			{"t": "“And the man? Has he been told his sentence?”", "c": 0, "then": [O_("Told? No. He will learn it on his body. That is the principle on which everything here is built. But sit, please. The machine first.", {"arm": "point", "at": "condemned", "weight": 0.7, "glance": [0.3, 2.6], "expr": "disdain", "dur": 11.2})]},
			{"t": "“That uniform must be heavy in this heat.”", "c": 0, "then": [O_("It is. But it means home. We do not want to lose touch with home.", {"expr": "pleased", "dur": 6.0})]},
		]},
	], func(): set_stage("greeted"))

func sit_tour() -> void:
	sit(); officer.follow = null; officer.go_to(OfficerCtl.SEAT_FRONT.x, OfficerCtl.SEAT_FRONT.y)
	set_stage("seated")   # (the next step no longer says "sit in the chair" while you are sitting in it)
	say([
		O_("Good. From there you have the whole of it.", {"expr": "pleased", "dur": 4.2}),
		O_("The apparatus has three parts. Over the years each has picked up a sort of popular name. The lower part is the Bed. The upper part is the Designer. And the part that hangs between them is the Harrow.", {"arm": "point", "at": "machine", "expr": "proud", "dur": 16.3}),
		O_("You will want to see them close. Stand, please. Begin with the Bed. Touch it, if you like. Nobody touches it anymore.", {"arm": "point", "at": "bed", "expr": "pleased", "dur": 10.0}),
	], func(): stand(); set_stage("tourBed"))

func tour_bed() -> void:
	S.inspected.bed = true
	say([
		N_("The Bed is covered all over with a layer of cotton wool, warm from the sun. Under your hand it trembles, very slightly.", {"look": "bed"}),
		O_("The man is laid here face down. Straps for the hands, the feet, the neck. And this little stub of felt, at the head, goes into his mouth. It keeps him from crying out, and from biting through his tongue.", {"arm": "point", "at": "felt", "expr": "proud", "dur": 17.2}),
		O_("Beside it, a little basin of warm rice pap, kept heated. He may take some with his tongue, if he likes. Around the sixth hour, he stops wanting it.", {"arm": "point", "at": "basin", "expr": "calm", "dur": 12.3}),
		{"who": "officer", "pose": {"look": "bed", "expr": "proud", "dur": 10.1}, "text": "When it runs, the Bed vibrates. The very smallest oscillations, side to side and up and down, in time with the Harrow.", "choices": [
			{"t": "“It’s carefully made.”", "c": 1, "then": [O_("Thank you. I cut the felt myself, when the supply ships stopped coming.", {"expr": "disappointed", "dur": 6.5})]},
			{"t": "“Why the cotton wool?”", "c": 1, "then": [O_("You will understand soon enough. Everything here has a purpose.", {"expr": "proud", "dur": 5.8})]},
			{"t": "Take your hand away.", "c": 0, "then": [N_("The Officer watches your hand leave the Bed. He says nothing about it.", {"look": "hand"})]},
		]},
		O_("The Bed and the Designer each have their own electric battery. The Bed needs it for itself. The Designer needs it for the Harrow. Now look up. The Designer.", {"arm": "point", "at": "designer", "expr": "proud", "dur": 13.0}),
	], func(): set_stage("tourDesigner"))

func tour_designer() -> void:
	S.inspected.designer = true
	say([
		N_("High above you, a dark chest of wood and iron. Brass gears turn slowly across its face. One of them squeals each time it comes round."),
		O_("The Designer holds the gears that guide the Harrow. Every movement is set by a drawing. The old Commandant’s drawings. I still use them. I use nothing else.", {"arm": "point", "at": "designer", "expr": "proud", "dur": 13.0}),
		{"who": "officer", "pose": {"look": "designer", "expr": "disappointed", "dur": 8.0}, "text": "That noise is one worn cog. I have asked the new Commandant for a replacement eleven times.", "choices": [
			{"t": "“I could mention it to him.”", "c": 1, "then": [O_("Could you? No. No, better not. He would only use it against the machine. Let it be our secret.", {"expr": "worried", "dur": 8.2})]},
			{"t": "Say nothing.", "c": 0, "then": [N_("The cog squeals again. The Officer winces as if it were his own joint.", {"look": "designer", "expr": "wince", "dur": 2.4, "squeak": true, "after": "disappointed"})]},
		]},
		O_("And between them, the Harrow. The heart of it.", {"arm": "point", "at": "harrow", "expr": "rapture", "dur": 4.5}),
	], func(): set_stage("tourHarrow"))

func tour_harrow() -> void:
	S.inspected.harrow = true
	set_stage("drawings")
	say([
		N_("A long pane of glass and, set beneath it, needles. Hundreds of them, long and short in alternating rows, finer than hair.", {"look": "harrow"}),
		O_("The Harrow is glass so that anyone may watch the inscription being made. The long needles write. The short ones spray water to wash the script and keep it clear.", {"arm": "point", "at": "harrow", "expr": "excited", "dur": 13.4}),
		{"who": "officer", "pose": {"arm": "point", "at": "condemned", "weight": 0.75, "glance": [0.3, 3.4], "expr": "disdain", "dur": 12.8}, "text": "The sentence, for this man: HONOUR THY SUPERIORS. Twelve hours, and the Harrow will have written it deeply enough for him to decipher it with his wounds.", "choices": [
			{"t": "“Does he know his sentence?”", "c": 0, "then": [O_("There would be no point in telling him. He will learn it on his body.", {"expr": "disdain", "dur": 6.3, "look": "condemned", "glance": [0.25, 3.0]})]},
			{"t": "“Twelve hours…”", "c": 1, "then": [O_("In the sixth hour — you will see — understanding dawns even on the dullest. It is transfiguration.", {"expr": "rapture", "dur": 8.5})]},
			{"t": "Say nothing.", "c": 1, "then": [N_("The Officer takes your silence for interest. He is pleased.", {"look": "player", "expr": "pleased", "dur": 5})]},
		]},
		O_("Would you care to see the drawings? The old Commandant designed them himself. I keep them here. Against my heart. No one may touch them. You may look.", {"arm": "present", "keep": true, "expr": "excited", "dur": 12.5}),
	], open_drawings)

func trial() -> void:
	set_stage("trial")
	say([
		N_("The Officer folds the drawings and returns them to his breast pocket. He makes no comment.", {"arm": "pocket"}),
		O_("You should know the case, so you do not think you are watching something unjust. This man was servant to a captain. His duty was to rise every hour through the night and salute the captain’s door.", {"arm": "point", "at": "condemned", "weight": 0.7, "glance": [0.3, 3.4], "expr": "disdain", "dur": 16.1}),
		O_("Last night at two, the captain opened the door and found him asleep. When he was struck across the face, he did not beg pardon. He seized his master by the legs and threatened him.", {"expr": "disdain", "dur": 14.8, "look": "condemned", "glance": [0.4, 4.2]}),
		{"who": "officer", "pose": {"expr": "stern", "dur": 8.3}, "text": "The captain came to me an hour ago. I wrote down his statement and passed the sentence at once.", "choices": [
			{"t": "“Without a hearing?”", "c": 0, "then": [O_("Had I questioned him first, there would only have been confusion. He would have lied. I would have caught him in the lie, and he would have lied again. Guilt is never to be doubted.", {"expr": "stern", "dur": 14.9})]},
			{"t": "“I see.”", "c": 1, "then": [O_("I knew you would. Guilt is never to be doubted.", {"expr": "stern", "dur": 4.6})]},
		]},
		O_("You should have seen an execution in the old days. The whole valley was packed with people, all the way up the slopes. Nobody stayed away.", {"arm": "point", "at": "slopes", "face": true, "expr": "excited", "dur": 11.6}),
		func(): vision_want = 1.0; audio.fanfare(),
		O_("The Commandant came with his ladies. Fanfares woke the whole camp at dawn. I reported that all was ready, and the entire company stood around the machine.", {"look": "slopes", "expr": "rapture", "dur": 12.8}),
		O_("The children were given the places in front. How we all took in the look of transfiguration on that face. What times those were, my friend.", {"arm": "point", "at": "children", "weight": 0.8, "expr": "rapture", "dur": 11.7}),
		func(): vision_want = 0.0,
		N_("The slopes are empty again. Bare rock, and the heat."),
		O_("Now? Not one of them comes. The new Commandant has his own ideas.", {"expr": "disappointed", "dur": 6.0}),
		O_("Soldier. Prepare him.", {"arm": "point", "at": "soldier", "face": true, "expr": "stern", "dur": 3.5}),
	], preparation)

const OFFICER_BEGUN := [
	"You see? Already the first shallow lines.",
	"At the sixth hour the Bed turns him over. Gently. You will hear the tempo change.",
	"The new Commandant’s ladies stuff the condemned with sweets before they come to me. Then they ruin my felt.",
	"Stay, please. The new Commandant’s people never stay.",
]
const PART_NAME := {"bed": "Bed", "designer": "Designer", "harrow": "Harrow"}
const TOUR_WANTS := {"tourBed": "bed", "tourDesigner": "designer", "tourHarrow": "harrow"}
const PART_IDLE := {
	"bed": "The cotton wool, the straps, the stub of felt, the little basin of pap. The Bed hums under your palm.",
	"designer": "The gears turn. The worn one squeals as it comes round.",
	"harrow": "The needles, under glass, finer than hair.",
}

func act(k: String) -> void:
	# the preparation's puzzles take over some objects while they are in play
	if puzzles.handle(k): return
	match k:
		"lying":
			if chars.officer.lying:
				say([N_("His face is as it was in life: calm and convinced. There is no sign of the promised transfiguration." if S.machine == "dead" else "He lies very still under the Harrow, the felt in his mouth, his eyes on nothing.")])
			else: act("condemned")
		"jacket": say([N_("His jacket, folded with great care, the two ladies’ handkerchiefs laid on top.")])
		"workers":
			if S.stage == "teahouse":
				say([
					N_("Dock workers, poor and humble men with short black beards, sit over their cups. They look up when you come in."),
					N_("You ask after the old Commandant. One of them nods toward a table at the back of the room. He is buried there, he says. The priest would not give him a place in the churchyard."),
				], func(): set_stage("grave"))
			else: say([N_("They watch you, waiting to see what you will make of it.")])
		"grave":
			if S.stage == "grave": read_grave()
		"boat":
			if S.stage == "harbour": to_the_steamer()
			else: say([N_("A boatman, waiting in his boat at the end of the pier.")])
		"officer":
			if S.ending != null or S.stage in ["arrive", "descending"]: return
			if S.stage in ["begun", "done"] and not S.verdictAsked: verdict(); return
			if S.stage == "greeted": say([O_("The chair, please. I have arranged the angles.", {"arm": "point", "at": "chair", "expr": "pleased", "dur": 4.5})]); return
			if S.stage.begins_with("tour"): say([O_("Go on. I will explain as you look.", {"arm": "point", "at": "machine", "weight": 0.7, "expr": "pleased", "dur": 3.6})]); return
			if S.stage in ["begun", "done"]:
				var warm := " My friend." if S.complicity >= 4 else ""
				var i: int = S.officerLine % OFFICER_BEGUN.size(); S.officerLine += 1
				var poses := [{"arm": "point", "at": "harrow", "expr": "proud", "dur": 4}, {"arm": "point", "at": "bed", "expr": "proud", "dur": 6}, {"expr": "disappointed", "dur": 7}, {"look": "player", "expr": "disappointed", "dur": 5}]
				say([O_(OFFICER_BEGUN[i] + warm, poses[i])])
		"condemned":
			S.visits.condemned = S.visits.get("condemned", 0) + 1
			var v: int = S.visits.condemned
			if chars.condemned.lying:
				say([N_("His face is turned toward the sand, away from you." if S.complicity >= 3 else "His eyes find you and stay on you. You are the only thing here he does not understand yet.")]); return
			if v > 1:
				say([N_("He is watching the Officer now, not you." if S.nodded == false else "Wherever you look, he looks. He wants to understand what you understand.")]); return
			say([
				N_("A dull-looking, wide-mouthed man with wild hair, chained at the wrists, the ankles and the neck. The small chains run to one heavy chain in the Soldier’s hand."),
				{"who": "n", "text": "He looks so like a submissive dog that you feel he could be let loose on the slopes and would come running at the first whistle.", "choices": [
					{"t": "Nod to him.", "c": 0, "fx": func(): S.nodded = true; chars.condemned.mood = {"browUp": 0.35, "smile": 0.18}, "then": [N_("He nods back, eagerly, as if you had promised him something.")]},
					{"t": "Look away.", "c": 1, "fx": func(): S.nodded = false; chars.condemned.mood = {"browUp": 0.6, "frown": 0.45, "press": 0.25, "lookDown": 0.3}, "then": [N_("When you look back, he is watching the Officer instead.")]},
				]},
			])
		"soldier":
			if chars.condemned.lying: say([N_("He holds the strap at the man’s wrist. When you come near, his grip loosens, very slightly. He does not look at you.")])
			else: say([N_("A soldier, half asleep in the heat, holding the heavy chain. He doesn’t understand the Officer’s French either. He says nothing.")])
		"bed", "designer", "harrow": part_act(k)
		"wheel":
			S.wheel = true; S.complicity += 0.5
			if chars.condemned.lying: say([N_("The wheel is warm. The Officer watches your hand with a terrible hope.", {"look": "wheel", "expr": "hopeful", "dur": 5})])
			elif S.stage in ["arrive", "descending"]: say([N_("A brass wheel on an iron post, polished bright by one man’s hands.")])
			else: say([O_("Gently. Please. You turn it the way you would tune a violin.", {"look": "wheel", "expr": "worried", "dur": 3})])
		"oil": say([N_("A can of machine oil. Nearly empty. There is no more on the island.")])
		"battery": say([N_("An electric battery in a wooden crate, its glass jars clouded. Cables run from it to the Bed and up one brass post to the Designer.")])
		"pit":
			if chars.condemned.lying: say([N_("The pit waits beside the Bed. You understand now which way the Harrow will tip him, when it is finished.")])
			else: say([N_("A pit, freshly dug, beside the machine. The earth from it is heaped on the far side. Nobody mentions it.")])
		"chair":
			if S.stage == "greeted": sit_tour()
			elif S.stage == "begun": end_stay()
			elif S.stage == "done": sit()
			elif S.stage in ["arrive", "descending"]: say([N_("A cane chair, set out in the full sun, facing the machine. It is for you.")])
			else: say([O_("Later. Come and look first.", {"arm": "point", "at": "machine", "weight": 0.8, "expr": "pleased", "dur": 3.5})])
		"ladder":
			if player.up: climb_down()
			elif S.stage in ["prepClimb", "prepGears"]: climb_up()
			else: say([N_("An iron ladder up to the Designer. The rungs are worn bright in the middle, by one man’s boots.")])

func part_act(k: String) -> void:
	var want = TOUR_WANTS.get(S.stage, null)
	if want != null:
		if k != want:
			say([O_("The " + PART_NAME[want] + " first, if you please. Otherwise none of it makes sense.", {"arm": "point", "at": want})]); return
		S.complicity += 1
		match k:
			"bed": tour_bed()
			"designer": tour_designer()
			"harrow": tour_harrow()
		return
	if S.stage in ["arrive", "descending"]: say([N_("Three storeys of brass, glass and iron, ticking in the heat like an insect considering something.")]); return
	if S.stage == "greeted": say([O_("Patience. Sit first. I have arranged the angles.", {"arm": "point", "at": "chair", "expr": "pleased", "dur": 4.7})]); return
	if chars.condemned.lying and k != "designer": say([N_("You look at the " + PART_NAME[k] + ". You make yourself look only at the " + PART_NAME[k] + ".")]); return
	say([N_(PART_IDLE[k])])

func label_for(k) -> String:
	if k == null: return ""
	var pl = puzzles.label(k)
	if pl != null: return pl
	if k == "lying": return "Look at the Officer" if chars.officer.lying else "Look at the condemned man"
	if k == "jacket": return "The Officer’s jacket"
	if k == "workers": return "Ask about the old Commandant" if S.stage == "teahouse" else "The dock workers"
	if k == "grave": return "Look under the table" if S.stage == "grave" else ""
	if k == "boat": return "Talk to the boatman" if S.stage == "harbour" else "The boatman"
	if S.ending != null and k in ["chair", "officer"]: return ""
	var want = TOUR_WANTS.get(S.stage, null)
	match k:
		"officer": return "" if S.stage in ["arrive", "descending"] else "Talk to the Officer"
		"condemned": return "Look at the condemned man"
		"soldier": return "Look at the Soldier"
		"bed", "designer", "harrow": return ("Inspect the " if want == k else "The ") + PART_NAME[k]
		"wheel": return "Turn the brass wheel"
		"oil": return "Oil can"
		"battery": return "The batteries"
		"pit": return "The pit"
		"ladder": return "Climb down" if player.up else ("Climb the ladder" if S.stage in ["prepClimb", "prepGears"] else "The ladder")
		"chair": return "Sit and watch" if S.stage == "begun" else ("Sit in the cane chair" if S.stage == "greeted" else "Cane chair")
	return ""

# ---------- the drawings ----------

var drawings_done = null
func open_drawings() -> void:
	_capture(false)
	ui.open_drawings(drawing_tex, null)

func drawings_p(hint: String, closer: String) -> void:
	if film and film.skip_drawings: return
	var flag := [false]
	drawings_done = func(): flag[0] = true
	_capture(false)
	ui.open_drawings(drawing_tex, {"hint": hint, "closer": closer})
	while not flag[0]: await get_tree().process_frame

func close_drawings() -> void:
	var ctx = ui.draw_ctx
	if ctx == null:
		S.looked = "closer" if ui.DV.max >= 2.0 else "away"
		if ui.DV.max >= 2.0: S.complicity += 1
	ui.drawings.visible = false
	ui.draw_ctx = null
	_capture(true)
	if ctx != null:
		await wait(600)
		if drawings_done is Callable: drawings_done.call(); drawings_done = null
	else:
		await wait(1600)
		trial()

# ---------- the preparation ----------

func prep_lay() -> void:
	var Cn: Character = chars.condemned; var Sd: Character = chars.soldier
	lay_on_bed(Cn); Cn.mood = {"browUp": 0.7, "frown": 0.4, "blink": 0.4}
	Sd.position = Vector3(-0.3, 0, 1.25); Sd.rotation.y = PI
	COLLIDE.soldier.x = -0.3; COLLIDE.soldier.z = 1.25; COLLIDE.condemned.r = 0.0
	officer.mode = "stand"; officer.follow = null

func climb_up() -> void:
	flash()
	await wait(300)
	player.up = true; player.yaw = 0.62; player.pitch = -1.1

func climb_down() -> void:
	flash()
	await wait(300)
	player.up = false; player.pos = Vector3(2.3, 0, 0.5); player.yaw = 1.9; player.pitch = -0.15

func preparation() -> void:
	S.prep = {"straps": 0}; set_stage("prep")
	flash(); await wait(350); prep_lay()
	for i in 3: app.strap_state(i, "open")
	S.prepHarrow = Puzzles.harrow_at(0, 2, 3, -1)
	var helping := [false]
	await say_p([
		N_("The Soldier drags the man onto the Bed and lays him face down on the cotton wool. Then he stands there, blinking in the heat, as if he has forgotten what comes next.", {"look": "bed"}),
		{"who": "officer", "pose": {"arm": "point", "at": "bed", "expr": "disappointed", "dur": 8}, "text": "You see what I must work with. Once there were twenty men for this. Would you lend me your hands? Only for a little while.", "choices": [
			{"t": "Help him.", "c": 1, "fx": func(): helping[0] = true},
			{"t": "Stand back and watch.", "c": 0, "then": [O_("As you wish. The Soldier and I will manage. We always manage.", {"expr": "disappointed", "dur": 5})]},
		]},
	])
	if not helping[0]:
		await say_p([
			N_("The Soldier pulls the straps tight. The neck strap tears; the Officer swears softly and loops the Soldier’s chain through the buckle instead.", {"look": "bed"}),
			N_("The Bed will not start. The Officer fills a dry battery jar from the Soldier’s canteen and rewires it, muttering. He climbs the ladder, takes a cog wrapped in one of the ladies’ handkerchiefs from his collar, and fits it into the Designer. Then he steers the Harrow down onto the man with the brass wheel, a hair at a time.", {"look": "designer"}),
		])
		for i in 3: app.strap_state(i, "chain" if i == 2 else "closed")
		S.cogFixed = true
		finish_prep(false); return
	await puzzles.run_preparation()
	finish_prep(true)

func finish_prep(helped: bool) -> void:
	if player.up:
		climb_down(); await wait(500)
	S.prepHarrow = null
	var lines := []
	if helped: lines.append(O_("There. Exactly there. You have a feeling for it, my friend.", {"look": "player", "expr": "delighted", "dur": 5}))
	begin_procedure(true)
	await say_p(lines + [
		N_("The Harrow settles. Its needles touch."),
		O_("Twelve hours. It begins now.", {"look": "bed", "expr": "determined", "dur": 3.5}),
	])
	set_stage("begun"); caption("The clock has appeared. It will not pause for menus, for dialogue, or for you.", 7)

# ---------- the verdict and the ending ----------

func verdict() -> void:
	S.verdictAsked = true
	say([
		# His plea, as the story has it before the question: the procedure hangs on what this visitor will say, and the
		# Officer knows it. Without it his "Then the time has come" answered nothing one had heard. (Voiced by
		# tools/voice_line.py: these three lines are not in the first game.)
		O_("The new Commandant means to end all this. He lacks only a reason, and tomorrow he will ask you for one.", {"look": "player", "expr": "worried", "dur": 7.0}),
		O_("He will call your answer the judgment of the world. I am the last who speaks for the machine.", {"look": "bed", "expr": "stern", "dur": 5.9}),
		O_("Help me. Say that you saw justice done here, and I will do the rest.", {"look": "player", "expr": "hopeful", "dur": 4.5}),
		{"who": "officer", "pose": {"look": "player", "expr": "hopeful", "dur": 8.4}, "text": "So. You have seen it working. Tell me plainly. What will you say to the new Commandant tomorrow?", "choices": [
			{"t": "“I am opposed to this procedure.”", "c": 0, "fx": func(): S.verdict = "opposed", "then": [
				N_("For a while the Officer says nothing. He looks at the man on the Bed, at the Harrow, at you. Then he smiles, as though something had been decided long ago.", {"look": "bed", "expr": "sad", "dur": 6}),
				O_("Then the time has come.", {"look": "player", "expr": "calm", "dur": 3.5}),
			]},
			{"t": "“That it is remarkable.”", "c": 1, "then": [O_("I knew it. I knew you would understand.", {"expr": "delighted", "dur": 4.0})]},
			{"t": "Say nothing.", "c": 0, "then": [N_("He waits. When you say nothing, he nods, as if you had answered.")]},
		]},
	], func(): if S.verdict == "opposed": ending_a())

func stand_up(c: Character, x: float, z: float, yaw: float) -> void:
	c.lying = false
	c.model.reparent(c, false)
	c.model.position = Vector3.ZERO; c.model.rotation = Vector3.ZERO
	c.position = Vector3(x, Terrain.ground_at(x, z), z); c.rotation.y = yaw
	c.proxy.collision_layer = 2; lying_proxy.collision_layer = 0

func lay_on_bed(c: Character) -> void:
	c.lying = true
	c.model.reparent(lying_inner, false)
	c.model.position = Vector3.ZERO; c.model.rotation = Vector3.ZERO
	c.proxy.collision_layer = 0; lying_proxy.collision_layer = 2
	c.play("breathe", 0.1)

func strip_officer() -> void:
	var Of: Character = chars.officer
	Of.stripped = true
	Of.remove_garment()
	if Of.body_mat: Of.body_mat.albedo_texture = officer_under
	if jacket.get_child_count() == 0:
		U.add(jacket, U.box(0.42, 0.07, 0.32), Mats.col(0x232a3a, 0.85), Vector3(0, 0.035, 0))
		for x in [-0.12, 0.12]: U.add(jacket, U.box(0.1, 0.015, 0.12), Mats.col(0xc9a23e, 0.35, 0.7), Vector3(x, 0.078, -0.08))
		var hk := Mats.std(Color.WHITE, 1.0); hk.cull_mode = BaseMaterial3D.CULL_DISABLED
		for s in [-1, 1]:
			var q := QuadMesh.new(); q.size = Vector2(0.12, 0.12)
			var h := U.add(jacket, q, hk, Vector3(s * 0.05, 0.074, 0.06)); h.rotation = Vector3(-PI / 2, 0, s * 0.5)
		var b := StaticBody3D.new(); b.collision_layer = 2; b.set_meta("key", "jacket")
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(0.5, 0.2, 0.4); cs.shape = bs; b.add_child(cs); jacket.add_child(b)
	jacket.visible = true

## cogwheels shaking loose: they lift out of the Designer, fall, roll across the sand and topple
## (thrown forward at 1.9 to 2.8 m/s: at 1.2 the slowest came down a hand's breadth behind the backs of the two men
## standing at the Bed, and from the front one saw a cog fall through the Soldier)
func loosen(entry: Dictionary) -> void:
	var g: Node3D = entry.g
	entry.loose = true
	var xf := g.global_transform
	g.reparent(self, false); g.global_transform = xf
	g.rotation_order = EULER_ORDER_YXZ
	loose_cogs.append({"g": g, "r": entry.get("r", 0.15), "v": Vector3((randf() - 0.5) * 1.4, 0.6 + randf() * 0.9, 1.9 + randf() * 0.9), "state": "fly", "tilt": 0.0, "roll": g.rotation.z})
	audio.clank(1.0)

func spare_cog() -> void:
	var r := 0.06 + randf() * 0.12
	var g := U.grp(self, Vector3((randf() - 0.5) * 1.8, 4.95, 0.2 + randf() * 0.3))
	U.add(g, U.gear(r, roundi(9 + r * 70), 0.035), Mats.get_mat("gold" if randf() < 0.5 else "brass_bright"))
	loosen({"g": g, "r": r})

func update_cogs(dt: float) -> void:
	for c in loose_cogs:
		var g: Node3D = c.g
		var ground := Terrain.ground_at(g.position.x, g.position.z)
		if c.state == "fly":
			c.v.y -= 9.8 * dt; g.position += c.v * dt; c.roll += dt * 6.0
			if g.position.y - c.r <= ground:
				g.position.y = ground + c.r; c.v.y = -c.v.y * 0.32; c.v.x *= 0.75; c.v.z *= 0.75
				if absf(c.v.y) < 0.9:
					c.state = "roll"; audio.clank(0.6)
				else: audio.clank(0.8)
		elif c.state == "roll":
			var sp := Vector2(c.v.x, c.v.z).length()
			c.v *= maxf(0.0, 1.0 - dt * 0.9); c.v.y = 0.0
			g.position.x += c.v.x * dt; g.position.z += c.v.z * dt; g.position.y = Terrain.ground_at(g.position.x, g.position.z) + c.r
			c.roll -= sp / c.r * dt
			if sp < 0.3: c.state = "topple"
		elif c.state == "topple":
			c.tilt = minf(PI / 2, c.tilt + dt * (1.5 + c.tilt * 4.0))
			g.position.y = Terrain.ground_at(g.position.x, g.position.z) + maxf(0.025, c.r * cos(c.tilt))
			if c.tilt >= PI / 2:
				c.state = "still"; audio.clank(0.4)
		if c.state != "still":
			# (it comes round to the way it is going over its first quarter of a second: it used to face that way
			# from the frame it came loose, a quarter turn in one frame)
			c.age = c.get("age", 0.0) + dt
			var facing: float = atan2(c.v.x, c.v.z) + PI / 2
			c.yaw = lerp_angle(c.get("yaw", g.rotation.y), facing, 1.0 - exp(-dt * 9.0 * U.ss(0.0, 0.25, c.age)))
			g.rotation = Vector3(c.tilt, c.yaw, c.roll)

func ending_a() -> void:
	app.straps_reset(); S.prepHarrow = null
	var Of: Character = chars.officer; var Cn: Character = chars.condemned
	S.ending = "free"; set_stage("ending"); officer.mode = "stand"; officer.follow = null
	S.machine = "stopped"
	await officer.walk_to(1.3, 1.5)
	flash(); await wait(350)
	S.unchained = true; stand_up(Cn, 1.05, 2.45, PI * 0.85); Cn.play("idle", 0.2)
	Cn.mood = {"smile": 0.35, "browUp": 0.35}; Cn.stripped = true
	COLLIDE.condemned.x = 1.05; COLLIDE.condemned.z = 2.45; COLLIDE.condemned.r = 0.42
	await say_p([
		N_("He goes to the Bed and loosens the straps himself. The condemned man sits up, then climbs down, not understanding. The Soldier helps him back into his shirt.", {"look": "condemned"}),
		O_("You are free.", {"arm": "point", "at": "condemned", "weight": 0.6, "face": true, "expr": "calm", "dur": 3.5}),
		N_("He says it in the man’s own language, the only words of it he seems to know. The man looks from the Officer to you and back, and slowly begins to grin.", {"look": "condemned"}),
	])
	Cn.mood = {"smile": 0.6, "squint": 0.3}
	await say_p([O_("Be just. That is what it says. Look. Be just.", {"arm": "present", "keep": true, "expr": "excited", "dur": 4.5})])
	await drawings_p("He says it reads: BE JUST.", "You still cannot make out a single letter.")
	await say_p([
		{"who": "officer", "pose": {"look": "player", "expr": "excited", "dur": 5.0}, "text": "Be just! It is written there as plainly as anything.", "choices": [{"t": "“Perhaps it is.”", "c": 0}, {"t": "“I cannot read it.”", "c": 0}]},
		O_("Then I will set it myself.", {"look": "designer", "expr": "determined", "dur": 3.5}),
	])
	await officer.walk_to(1.15, 1.45)
	await say_p([N_("He reaches up into the Designer and resets the gears one by one, with great care, the way another man might tune an instrument.", {"arm": "point", "at": "designer", "keep": true})])
	officer.set_pose(null)
	flash(); await wait(350); strip_officer()
	await say_p([N_("Then he takes off his jacket. He folds it neatly, lays it on the sand, and puts the two ladies’ handkerchiefs on top.", {"look": "jacket"})])
	await officer.walk_to(0.55, 1.5)
	flash(); await wait(350)
	lay_on_bed(Of); Of.mood = {}; Of.blink_t = 1e9; COLLIDE.officer.r = 0.0
	stand_up(Cn, -0.95, 1.35, PI * 0.95); Cn.mood = {"smile": 0.4, "browUp": 0.2}
	COLLIDE.condemned.x = -0.95; COLLIDE.condemned.z = 1.35
	await say_p([N_("He lies down on the Bed. Before he can reach for the straps, the condemned man and the Soldier fasten them for him, the condemned man most eagerly of all. The felt goes into his mouth.")])
	S.ending = "running"; S.silentRun = true; S.machine = "running"
	# The Officer's own twelve hours (in the game; the film shows no clock). The clock starts again from the top as
	# the machine starts on him, running fast enough to be seen to run (two minutes a second); and when the machine
	# comes apart, all that is left of the twelve hours is gone in the ten seconds that takes, so that it stands at
	# 00:00:00 as he dies: the Harrow swings aside with the body "as it usually did only in the twelfth hour".
	# (Until now the clock went on counting the condemned man's hours through all of this.)
	S.ownT = 0.0; S.ownRate = 120.0; ui.clock_label.text = "12:00:00"; ui.clock_box.visible = film == null
	caption("The machine starts by itself. Nobody touches the wheel. It runs in silence; even the worn cog makes no sound.", 7)
	await wait(7500)
	S.machine = "breaking"; audio.grind(true)
	S.ownRate = (43200.0 - S.ownT) / 10.3
	caption("The Designer’s face begins to shudder. A cogwheel works itself loose, lifts free, falls, and rolls across the sand.", 8)
	var front := app.gears.filter(func(e): return e.front)
	for i in front.size():
		get_tree().create_timer(0.6 + i * 1.1).timeout.connect(loosen.bind(front[i]))
	for i in 9: get_tree().create_timer(1.5 + i * 0.9).timeout.connect(spare_cog)
	await wait(10500)
	S.machine = "dead"; audio.grind(false)
	S.ownT = 43200.0; S.ownRate = 0.0; ui.clock_label.text = "00:00:00"            # (it stands at nothing for a moment)
	get_tree().create_timer(3.0).timeout.connect(func(): ui.clock_box.visible = false)
	await say_p([
		N_("The machine is still. It has not written anything. It has only killed."),
		N_("The Officer’s face is as it was in life: calm and convinced. There is no sign of the promised transfiguration. The point of the great iron spike has gone through his forehead."),
	])
	S.ending = "town"; S.townOpen = true; S.followers = true; trail.clear(); trail.append(player.pos)
	set_stage("town")
	caption("The Soldier and the condemned man stand waiting. When you start up the path, they follow.", 6)

func trail_point(behind: float):
	var acc := 0.0; var prev: Vector3 = player.pos
	for i in range(trail.size() - 1, -1, -1):
		var p: Vector3 = trail[i]
		acc += Vector2(p.x - prev.x, p.z - prev.z).length()
		if acc >= behind: return p
		prev = p
	return null

func update_followers(dt: float) -> void:
	if not S.inBoat:
		var last = trail.back() if not trail.is_empty() else null
		if last == null or Vector2(player.pos.x - last.x, player.pos.z - last.z).length() > 0.5:
			trail.append(player.pos)
			if trail.size() > 400: trail.pop_front()
	for pair in [[chars.soldier, 1.8], [chars.condemned, 3.0]]:
		var c: Character = pair[0]
		if c.lying: continue
		var goal = c.goal if c.goal != null else trail_point(pair[1])
		var moving := false
		var d := 0.0; var dx := 0.0; var dz := 0.0
		if goal != null:
			dx = goal.x - c.position.x; dz = goal.z - c.position.z
			d = Vector2(dx, dz).length()
		# set off once the gap has opened, and keep going until nearly there: no stopping and starting at every step
		var going: bool = c.get_meta("going", false)
		going = d > (0.2 if going else 0.7)
		c.set_meta("going", going)
		# a hurrying walk at most: long strides, never a run of tiny steps. They fall behind you and come up when you stop.
		var want := 0.0
		# (a brisk walk when you are a few steps ahead, a run when you have left them well behind or they are told to)
		if going: want = minf(2.5 if c.run else (2.4 if d > 7.0 else (1.55 if d > 3.0 else 1.0)), maxf(0.3, d * 1.5))
		# they set off and come to a stop with their own clips, at the pace those clips keep; otherwise the speed is eased
		if c.gait_phase == "start": c.vel = c.start_speed()
		elif c.gait_phase == "stop": c.vel = c.stop_speed(d)
		elif going and c.vel < 0.1 and d > 2.0 and c.begin_start(want): c.vel = c.start_speed()
		elif going and c.vel > 0.6 and d <= c.stop_need(c.vel) + 0.2 and c.begin_stop(maxf(d - 0.1, 0.05)): c.vel = c.stop_speed(d)
		else: c.vel = lerpf(c.vel, want, 1.0 - exp(-dt * (3.0 if want > c.vel else 5.0)))
		if (going or c.gait_phase == "stop") and c.vel > 0.03 and d > 0.02:
			var heading := atan2(dx, dz)
			officer.turn_to(c, heading, 5.0, dt)
			var sp := minf(d, c.vel * dt * maxf(0.0, cos(U.wrapa(heading - c.rotation.y))))
			c.position.x += dx / d * sp; c.position.z += dz / d * sp
			moving = sp > 0.00001
			if moving and c.gait_phase == "": c.set_pace(sp / maxf(dt, 1e-5))
		if not moving: c.gait_phase = ""
		var turning: bool = c.get_meta("turning", false)
		if not moving:
			# standing: the head and eyes follow you; the body only turns, with small steps, once you are well off to one side
			var face := atan2(cam.global_position.x - c.position.x, cam.global_position.z - c.position.z)
			var err := absf(U.wrapa(face - c.rotation.y))
			if err > deg_to_rad(50.0): turning = true
			elif err < deg_to_rad(12.0): turning = false
			if turning and not c.turn_toward(face, dt): turning = false
			if not turning: c.turning_clip = ""; c.set_standing()
		else:
			turning = false; c.turning_clip = ""
		c.set_meta("turning", turning)
		c.position.y = Terrain.ground_at(c.position.x, c.position.z)
		c.play(c.walk_clip() if moving else (c.turning_clip if c.turning_clip != "" else "idle"), 0.3)
		if not moving and Vector2(cam.global_position.x - c.position.x, cam.global_position.z - c.position.z).length() < 6.0:
			c.look_at_point(cam.global_position, 1.1, 0.06, dt)
	var tx := Terrain.tea_x()
	if S.stage == "town" and absf(player.pos.x - tx) < 3 and absf(player.pos.z - Terrain.TEA_Z) < 3.9:
		set_stage("teahouse")
		chars.soldier.goal = Vector3(tx + 3.9, 0, Terrain.TEA_Z - 1.0); chars.condemned.goal = Vector3(tx + 3.9, 0, Terrain.TEA_Z + 1.0)
		caption("The teahouse: a low, deep room, its walls and ceiling blackened with smoke. The Soldier and the condemned man stay outside.", 7)

func slide(obj: Node3D, dz: float, ms: int) -> void:
	var tw := create_tween()
	tw.tween_property(obj, "position:z", obj.position.z + dz, ms / 1000.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished

func read_grave() -> void:
	set_stage("boat")
	await say_p([N_("Two of the men get up and push the table aside.")])
	await slide(colony.grave_table, -1.0, 1400); S.tableMoved = true
	await say_p([N_("Underneath, a plain, low stone, small enough to hide under a table. The inscription is in letters so tiny you have to kneel to read it.")])
	_capture(false)
	ui.stone.visible = true
	await ui.stone_closed
	ui.stone.visible = false
	_capture(true)
	S.readGrave = true
	await say_p([
		{"who": "n", "text": "The men around you are smiling, as if they had read it with you, found it ridiculous, and were waiting for you to agree.", "choices": [
			{"t": "Hand out a few coins.", "c": 0, "fx": func(): S.coins = true, "then": [N_("You give each of them a few coins. They take them without a word.")]},
			{"t": "Pretend not to notice.", "c": 0, "then": [N_("You look at the stone a moment longer than you need to.")]},
		]},
	])
	await slide(colony.grave_table, 1.0, 1200); S.tableMoved = false
	chars.soldier.goal = null; chars.condemned.goal = null
	set_stage("harbour")

func to_the_steamer() -> void:
	set_stage("boat")
	await say_p([{"who": "n", "text": "The boatman will row you out to the steamer.", "choices": [{"t": "Climb down into the boat.", "c": 0}]}])
	flash(); await wait(350)
	S.inBoat = t; player.yaw = PI; player.pitch = -0.05
	var px := colony.px
	chars.soldier.goal = Vector3(px - 0.35, 0, 94.4); chars.condemned.goal = Vector3(px + 0.35, 0, 94.4)
	chars.soldier.run = true; chars.condemned.run = true
	chars.soldier.position = Vector3(px - 0.3, Terrain.ground_at(px, 80), 80); chars.condemned.position = Vector3(px + 0.3, Terrain.ground_at(px, 79), 79)
	await wait(1200)
	await say_p([{"who": "n", "text": "Footsteps on the boards behind you. The Soldier and the condemned man come running down the pier. They want to come too. The boat is already a few strokes out.", "choices": [
		{"t": "Lift the heavy knotted rope from the floor of the boat.", "c": 0, "fx": func(): S.rope = true, "then": [N_("You lift it and let them see it. They stop at the very edge of the boards and do not jump.")]},
		{"t": "Look away.", "c": 0, "then": [N_("When you look back they are standing at the very edge of the boards. Neither of them jumps.")]},
	]}])
	await wait(3500)
	show_end("Ending A · Canonical", "The Machine Falls Apart",
		"The boat pulls away across flat, bright water toward the steamer. On the pier the Soldier and the condemned man stand where they stopped, growing smaller. Behind them, in a low room blackened with smoke, the old Commandant waits under a table to rise again.",
		"Even martyrdom requires maintenance.", false)

# ---------- procedure, sitting, endings ----------

func begin_procedure(with_flash: bool) -> void:
	if with_flash: flash()
	var Cn: Character = chars.condemned; var Sd: Character = chars.soldier
	if not Cn.lying: lay_on_bed(Cn)
	S.machine = "running"
	Cn.mood = {"browUp": 0.7, "frown": 0.4, "blink": 0.55}
	Sd.position = Vector3(-0.3, 0, 1.25); Sd.rotation.y = PI
	COLLIDE.soldier.x = -0.3; COLLIDE.soldier.z = 1.25; COLLIDE.condemned.r = 0.0
	officer.q = officer.q.filter(func(st): return not st.has("walk")); officer.mode = "wheel"
	if not with_flash:
		chars.officer.position = Vector3(2.2, 0, 1.0); officer.q.clear()
	if not S.clockStart: S.clockStart = maxi(1, U.now_ms())
	# The showcase film shows no clock at all (the user: "the timer in top corner should reflect the actual story",
	# then: "is there really a clock while the officer gets killed in the book?"). There is no clock in Kafka, and
	# the machine is never started on the condemned man there: the Officer pleads first, and frees him. The clock is
	# the game's own device and stays in the game.
	ui.clock_box.visible = film == null

func sit() -> void:
	player.seated = true; player.yaw = 0.0; player.pitch = -0.08

func stand() -> void:
	player.seated = false; player.pos = Vector3(-0.3, 0, 3.85)

func complicity_line() -> String:
	if S.complicity < 2.5: return "The Officer thinks of you as a polite visitor."
	if S.complicity < 5: return "The Officer has started calling you his friend."
	return "The Officer has begun explaining things to you as if you might one day need to run it."

func summary() -> Array:
	var parts := 0
	for k in ["bed", "designer", "harrow"]:
		if S.inspected.get(k, false): parts += 1
	var out := ["You inspected " + (str(parts) + " of the 3 parts of the machine." if parts else "none of the machine.")]
	if S.looked == "closer": out.append("You looked closely at the drawings.")
	elif S.looked == "away": out.append("You looked away from the drawings. It was recorded.")
	if S.wheel: out.append("You touched the wheel.")
	if S.nodded == true: out.append("You nodded to the condemned man.")
	if S.nodded == false: out.append("You looked away from the condemned man.")
	if S.verdict == "opposed": out.append("You told the Officer you were opposed to the procedure.")
	if S.get("readGrave", false): out.append("You read the old Commandant’s stone.")
	if S.get("coins", false): out.append("You gave the men in the teahouse a few coins.")
	if S.get("rope", false): out.append("You lifted the rope.")
	if S.verdict == null: out.append(complicity_line())
	return out

func show_end(kicker: String, ttl: String, body: String, coda: String, can_stay: bool) -> void:
	ended = true; ui.dlg_hide()
	_capture(false)
	ui.show_end(kicker, ttl, body, summary(), coda, can_stay)

func end_stay() -> void:
	sit(); officer.set_pose({"look": "player", "expr": "convert", "dur": 9999, "keep": true})
	show_end("Ending B · Acquiescence", "The Guest Stays",
		"You sit down in the cane chair. The Officer smiles at you the way one smiles at a convert. Above the man, the Harrow begins its first shallow lines.",
		"Your account of the colony ends here. You have chosen to remain.", true)

func end_leave() -> void:
	var early: bool = not chars.condemned.lying
	show_end("Ending C · Refusal", "He Said Nothing",
		("You walk down toward the colony before anything has begun. " if early else "You walk down toward the colony. Behind you, faintly, the machine. ") +
		"The steamer is not ready to sail, so you wait in the harbour teahouse. Someone asks how you found the colony. Every answer you can think of is a pleasantry. You choose the kindest one.",
		"The steamer leaves at midnight, whatever you do.", false)

# =====================================================================================================
# input
# =====================================================================================================

func _capture(on: bool) -> void:
	if shot_path != "" or film: return   # (a recording never takes the mouse: its window is off-screen)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on: ui.pause.visible = false

func _resume_game() -> void:
	ui.pause.visible = false
	_capture(not D.choosing)
	if D.choosing and ui.dlg_choices.get_child_count() > 0:
		ui.focus_story_control.call_deferred(ui.dlg_choices.get_child(0))

func begin_game() -> void:
	audio.start()
	started = true; ui.title.visible = false
	_show_hud(true)
	set_stage(S.stage)
	_capture(true)
	caption("A small, deep, sandy valley, closed in on all sides by barren slopes. Below, someone has gone to trouble on your behalf.", 7)
	await wait(8500)
	if not D.active and S.stage == "arrive": caption("Behind you, at the foot of the path, the colony and the harbour.", 5)

## The story's own furniture: the next step, the crosshair, the key hints and the time of day. A repair done on the
## machine has its own words and its own Step back button, and these sat on top of them (the next step covered the
## steering's title and button; "Esc Menu" was wrong there, where Esc steps back), so they stand down meanwhile.
var _hud_on := false
func _show_hud(on: bool) -> void:
	_hud_on = on
	var shown: bool = on and not ui.working
	ui.objective.visible = shown; ui.cross.visible = shown; ui.toggles.visible = shown; ui.tod_label.visible = shown

func _update_toggles() -> void:
	ui.toggles.text = "ESC  Menu   ·   M  Sound %s   ·   V  Voice %s" % ["on" if audio.sound_on else "off", "on" if audio.voice_on else "off"]

func _unhandled_input(e: InputEvent) -> void:
	if not started or ui.modal.visible or ui.pause.visible: return
	# scripted runs (--autotest) ignore the real mouse and keyboard, so a recording is not knocked off course
	if "--autotest" in OS.get_cmdline_user_args() or film: return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.yaw -= e.relative.x * mouse_sensitivity
		player.pitch = clampf(player.pitch - e.relative.y * mouse_sensitivity, -1.35, 1.35)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if not ui.any_sheet_open() and not D.choosing: _capture(true)
		else: interact()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E, KEY_SPACE, KEY_ENTER: interact()
			KEY_1, KEY_2, KEY_3: choose(e.physical_keycode - KEY_1)
			KEY_M:
				_change_preference("sound", 0 if audio.sound_on else 1)
			KEY_V:
				_change_preference("voice", 0 if audio.voice_on else 1)
			KEY_F1, KEY_F2, KEY_F3, KEY_F4:
				_change_preference("quality", e.physical_keycode - KEY_F1)
			KEY_ESCAPE:
				if not ended and not ui.any_sheet_open():
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					ui.pause.visible = true
			KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
				if player.seated and not D.active and not ended and S.stage == "done": stand()

func interact() -> void:
	if not started or ended or ui.modal.visible or ui.pause.visible or ui.drawings.visible or ui.puzzle_host.visible or ui.stone.visible: return
	if D.active:
		if not D.choosing: next()
		return
	if player.seated:
		if S.stage == "done": stand()
		return
	if target_key != null: act(target_key)

# =====================================================================================================
# movement and collision
# =====================================================================================================

func collide(p: Vector3) -> Vector3:
	if S.townOpen:
		for b in colony.town_boxes:
			if is_same(b, colony.grave_box) and S.tableMoved: continue
			p = _box_push(p, b, 0.3)
	for b in BOXES: p = _box_push(p, b, 0.3)
	for k in COLLIDE:
		var c: Dictionary = COLLIDE[k]
		if c.r <= 0: continue
		var d := Vector2(p.x - c.x, p.z - c.z)
		var dl := d.length(); var rr: float = c.r + 0.3
		if dl < rr and dl > 1e-4:
			p.x = c.x + d.x / dl * rr; p.z = c.z + d.y / dl * rr
	return p

func _box_push(p: Vector3, b: Dictionary, m: float) -> Vector3:
	var bx: float = b.hx + m; var bz: float = b.hz + m
	var dx: float = p.x - b.x; var dz: float = p.z - b.z
	if absf(dx) < bx and absf(dz) < bz:
		if bx - absf(dx) < bz - absf(dz): p.x = b.x + (signf(dx) if dx != 0 else 1.0) * bx
		else: p.z = b.z + (signf(dz) if dz != 0 else 1.0) * bz
	return p

func try_move(mx: float, mz: float) -> void:
	var p: Vector3 = player.pos
	var h0 := Terrain.ground_at(p.x, p.z)
	for m in [[mx, mz], [mx, 0.0], [0.0, mz]]:
		var nx: float = p.x + m[0]; var nz: float = p.z + m[1]
		var d := Vector2(m[0], m[1]).length()
		if d < 1e-6: continue
		if nz > 43.5 and not S.townOpen: continue
		var h1 := Terrain.ground_at(nx, nz)
		if absf(nx) > 60 or nz > 95: continue
		# the pier: you can always step onto its boards (that also gets you out if you are ever in the water), and
		# off it, below the shoreline, is sea you cannot wade into. (Only blocking deep water let you step off its
		# side into the shallows, and the 40 cm back up to the boards then counted as too steep a climb.)
		var to_pier := _on_pier(nx, nz)
		# already in the water somehow (an old save, a push): any step back toward the boards is allowed
		var stranded := p.z > 72.5 and not _on_pier(p.x, p.z) and h0 < -3.02
		if stranded and absf(nx - colony.px) < absf(p.x - colony.px): to_pier = true
		if not to_pier:
			if h1 < -3.6: continue
			if nz > 72.5 and h1 < -3.02: continue
			if absf(h1 - h0) / d > 0.62: continue
		p.x = nx; p.z = nz; break
	player.pos = collide(p)

func marker_target():
	var tx := Terrain.tea_x()
	match S.stage:
		"greeted": return Vector3(0.4, 1.35, 4.4)
		"tourBed": return Vector3(0, 1.32, 0.62)
		"tourDesigner": return Vector3(0, 5.15, 0.62)
		"tourHarrow": return Vector3(0, 2.62, 0.6)
		"town": return Vector3(tx + 3.3, Terrain.TEA_Y + 2.9, Terrain.TEA_Z)
		"grave": return Vector3(tx - 2.2, Terrain.TEA_Y + 1.2, Terrain.TEA_Z + 2.4)
		"harbour": return Vector3(colony.boat.position.x, -2.4, 92.6)
	return null

# =====================================================================================================
# the frame
# =====================================================================================================

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)   # only real hitches; at 0.05 anything under 20 fps (or a 10 fps recording) ran in slow motion
	t += dt
	U.tick(dt)
	var at_work: bool = puzzles != null and puzzles.working_in_world()
	if at_work != ui.working:
		ui.working = at_work; _show_hud(_hud_on)
	var playing: bool = started and not ended and not D.active and not ui.any_sheet_open()
	if playing and not player.seated and not player.up and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var f := 0.0; var s := 0.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): f += 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): f -= 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): s -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): s += 1
		if f != 0 or s != 0:
			var sp := (4.6 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.9) * dt / Vector2(f, s).length()
			var sy := sin(player.yaw); var cy := cos(player.yaw)
			try_move((-sy * f + cy * s) * sp, (-cy * f - sy * s) * sp)
			var b0: float = player.bob
			player.bob += dt * (11.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 9.0)
			if floor(b0 / PI) != floor(player.bob / PI): _footstep(player.pos, 0.8)
	var eye_want := 1.12 if player.seated else 1.65
	player.eye += (eye_want - player.eye) * minf(1.0, dt * 6.0)
	var px: float = 0.4 if player.seated else player.pos.x
	var pz: float = 4.45 if player.seated else player.pos.z
	colony.town_view(player.pos.z > 47.0)
	if colony.boat and colony.sea:
		var sm: ShaderMaterial = colony.sea.get_active_material(0)
		sm.set_shader_parameter("hole", Vector4(colony.boat.global_position.x, colony.boat.global_position.z, 0.5, 1.55))   # inside the hull
		sm.set_shader_parameter("hole_yaw", colony.boat.global_rotation.y)
	cam.position = Vector3(px, Terrain.ground_at(px, pz) + player.eye + (0.0 if steady_camera else sin(player.bob) * 0.022), pz)
	if player.up: cam.position = Vector3(0.95, 4.35, 1.3)
	var afloat := Vector3.ZERO
	if S.inBoat and colony.boat:
		# The boat answers the oars and rides the water: it surges on each pull and slows between them, rises and
		# falls, noses up and down and rolls, and the boatman and you ride with it. (It slid away at one even speed,
		# rolling only, under a boatman and a camera that did not roll with it.)
		if _boat_y > 1e8: _boat_y = colony.boat.position.y; _boatman_y = chars.w1.position.y
		var way := U.ss(0.0, 2.6, t - S.inBoat)
		colony.boat.position.z += dt * 1.1 * way * (1.0 + 0.24 * sin(row_phase - 0.9))
		var heave := (sin(t * 0.93) * 0.03 + sin(t * 1.71 + 1.0) * 0.012) * way
		afloat = Vector3((sin(t * 0.93 + 1.3) * 0.016 - 0.012 * sin(row_phase - 0.9)) * way, 0.0, (sin(t * 1.3) * 0.03 + sin(t * 0.71 + 2.0) * 0.012) * (0.4 + 0.6 * way))
		colony.boat.position.y = _boat_y + heave
		colony.boat.rotation.x = afloat.x; colony.boat.rotation.z = afloat.z
		chars.w1.position.z = colony.boat.position.z + 0.65
		chars.w1.position.y = _boatman_y + heave + afloat.x * 0.65
		chars.w1.rotation.x = afloat.x; chars.w1.rotation.z = afloat.z
		cam.position = Vector3(colony.boat.position.x, -3.9 + 0.95 + heave - afloat.x * 0.35, colony.boat.position.z - 0.35)
	if not started: cam.rotation = Vector3(-0.12 + sin(t * 0.3) * 0.01, -0.1 + sin(t * 0.12) * 0.05, 0)
	else: cam.rotation = Vector3(player.pitch - afloat.x * 0.5, player.yaw, afloat.z * 0.5)
	if film: film.frame_camera(cam, dt)
	var cam_dir := -cam.global_basis.z
	var _t0 := Time.get_ticks_usec()
	atmos.update_daylight(dt, cam.global_position, cam_dir)
	prof.day += Time.get_ticks_usec() - _t0; _t0 = Time.get_ticks_usec()
	ui.tod_label.text = atmos.clock_text()
	# heat shimmer at midday, fading as the sun drops; the horizon's height on screen follows your pitch
	# (a repair's own camera is a metre from its work: no shimmer there, or it wobbled the plates and their lettering)
	var showing := get_viewport().get_camera_3d()
	var own_view: bool = showing == null or showing == cam
	post_mat.set_shader_parameter("heat", 0.0 if (steady_camera or not own_view) else U.ss(0.3, 0.8, atmos.sun_dir.y) * (1.0 - atmos.night))
	post_mat.set_shader_parameter("horizon_y", clampf(0.5 + tan(player.pitch) / tan(deg_to_rad(cam.fov * 0.5)) * 0.5, -1.0, 2.0))
	_machine(dt)
	prof.machine += Time.get_ticks_usec() - _t0; _t0 = Time.get_ticks_usec()
	# what the crosshair is on
	target_key = null
	gaze = cam.global_position + cam_dir * 8.0
	if started:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + cam_dir * 12.0, 2)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			gaze = hit.position
			var col: Object = hit.collider
			var k = col.get_meta("key") if col.has_meta("key") else null
			if k != null and col is Node3D and (col as Node3D).is_visible_in_tree() and playing and not player.seated and cam.global_position.distance_to(hit.position) <= RANGE.get(k, 3.0):
				target_key = k
	prof.ray += Time.get_ticks_usec() - _t0; _t0 = Time.get_ticks_usec()
	_characters(dt)
	prof.chars += Time.get_ticks_usec() - _t0; _t0 = Time.get_ticks_usec()
	var label := label_for(target_key)
	if player.seated and playing and S.stage == "done": label = "Stand up"
	# no interaction prompts while a line is on screen or a cutscene is running
	var cutscene: bool = S.stage == "ending"   # the Officer's last scene plays out; nothing to interact with
	ui.show_prompt(label if playing and not D.active and not ui.dlg.visible and not cutscene else "")
	ui.toggles.modulate.a = 0.0 if D.active else 1.0
	ui.set_cross(label != "")
	var mt = marker_target()
	# (the mote of light over the next thing to do is a help for the player, like the next-step box: the video has
	# none of it. It hung over the chair, the Designer, the stone's table and the boatman's head.)
	marker.visible = mt != null and started and not D.active and film == null
	if mt != null:
		marker.position = mt
		var dist: float = cam.global_position.distance_to(mt)
		var a := U.ss(2.5, 6.0, dist) * (0.55 + 0.25 * sin(t * 2.0))
		(marker.material_override as StandardMaterial3D).albedo_color.a = a
		marker.visible = marker.visible and a > 0.01
	vision += (vision_want - vision) * minf(1.0, dt * 0.7)
	crowd_mat.albedo_color.a = vision * 0.55; crowd.visible = vision > 0.01
	dust.global_position = cam.global_position + Vector3(0, -0.5, 0)
	drift.global_position = Vector3(cam.global_position.x, Terrain.ground_at(cam.global_position.x, cam.global_position.z) + 0.15, cam.global_position.z)
	# dialogue typing
	if D.active and D.typing:
		D.shown += dt * D.rate
		if D.shown >= D.cur.text.length(): finish_typing()
		else: ui.dlg_text(D.cur.text.substr(0, int(D.shown)))
	if playing and S.stage == "arrive" and Vector2(player.pos.x - 2.2, player.pos.z - 1.0).length() < 9: approach()
	if playing and not S.calledBack and player.pos.z > 20 and S.stage in ["greeted", "tourBed", "tourDesigner", "tourHarrow"]:
		S.calledBack = true; officer.set_pose({"arm": "call", "until": t + 2.8, "keep": true})
		caption("Behind you, the Officer calls something in French. You pretend not to hear it.", 5)
	if playing and player.pos.z > 42 and not exit_prompted and S.ending == null:
		exit_prompted = true
		var ran: bool = chars.condemned.lying
		say([
			N_("Below you, the colony: low houses washed white and ochre under red tiles, the Kommandantur with its flag, the teahouse, the harbour. Out on the water, the steamer. It does not sail until midnight."),
			{"who": "n", "text": "Behind you, very faintly, the machine." if ran else "Behind you, the Officer is waiting. Nothing has begun yet.", "choices": [
				{"t": "Go down to the harbour.", "c": 0, "fx": func(): get_tree().create_timer(0.05).timeout.connect(end_leave)},
				{"t": "Turn back.", "c": 0.5, "fx": func(): player.pos = Vector3(Terrain.path_x(40), 0, 40); player.yaw = 0.0},
			]},
		])
	if player.pos.z < 39: exit_prompted = false
	if S.ownT >= 0.0:
		if S.ownRate > 0.0:
			S.ownT = minf(43200.0, S.ownT + dt * S.ownRate)
			var left: float = 43200.0 - S.ownT
			ui.clock_label.text = "%02d:%02d:%02d" % [int(left / 3600), int(fmod(left, 3600) / 60), int(fmod(left, 60))]
	elif S.clockStart:
		var elapsed: float = (U.now_ms() - S.clockStart) / 1000.0 * 8.0
		var rem := maxf(0.0, 43200.0 - elapsed)
		ui.clock_label.text = "%02d:%02d:%02d" % [int(rem / 3600), int(fmod(rem, 3600) / 60), int(fmod(rem, 60))]
		var hour := mini(12, int(elapsed / 3600) + 1)
		if hour != S.hour:
			S.hour = hour
			var words := ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"]
			caption("Hour " + words[hour - 1] + ". The Bed’s hum drops a semitone.", 6)
	var running: bool = S.machine in ["running", "breaking"]
	if shot_path == "": atmos.dynamic_resolution(dt)
	if "--fpslog" in OS.get_cmdline_user_args() and Engine.get_process_frames() % 120 == 0: print("[fps] ", Engine.get_frames_per_second(), " scale ", snappedf(get_viewport().scaling_3d_scale, 0.01))
	audio.night = atmos.night
	audio.harbour_pos = Vector3(colony.px, -3.8, 96.0)
	audio.update(dt, chars.officer.head_pos(), cam.global_position, running, S.machine == "dead", S.hour)
	_squeak_timer(dt, running)
	_npc_steps()
	prof.rest += Time.get_ticks_usec() - _t0
	_shot()

var squeak_t := 4.0
var _walk_phase := {}

func _on_pier(x: float, z: float) -> bool:
	return absf(x - colony.px) <= 1.06 and z > 72.5 and z < 95.0

func _on_boards(p: Vector3) -> bool:
	# the pier and the teahouse floor are wood
	if absf(p.x - colony.px) < 1.15 and p.z > 73.0 and p.z < 95.0: return true
	return absf(p.x - Terrain.tea_x()) < 3.0 and absf(p.z - Terrain.TEA_Z) < 4.0

func _footstep(p: Vector3, vol: float) -> void:
	audio.step(Vector3(p.x, Terrain.ground_at(p.x, p.z), p.z), vol, _on_boards(p))

## everyone else's footsteps follow their walk cycle: one step at each quarter and three-quarter mark of the clip
func _npc_steps() -> void:
	for k in ["officer", "soldier", "condemned"]:
		var c: Character = chars[k]
		if not c.is_walking() or c.lying:
			_walk_phase.erase(k); continue
		var len_: float = c.anim.current_animation_length
		if len_ <= 0.0: continue
		var ph: float = c.anim.current_animation_position / len_
		var last: float = _walk_phase.get(k, ph)
		for mark in [0.25, 0.75]:
			if (last < mark and ph >= mark) or (last > ph and (ph >= mark or last < mark)):
				_footstep(c.position, 0.6); break
		_walk_phase[k] = ph
var prof := {"day": 0, "machine": 0, "ray": 0, "chars": 0, "rest": 0, "mod": 0}
func _squeak_timer(dt: float, running: bool) -> void:
	# (not in the video: there the reminder of a job to be done is only a beep every five seconds, for minutes on end)
	if film: return
	squeak_t -= dt
	if squeak_t <= 0:
		squeak_t = 3.2 if running else 5.5
		if not S.silentRun and S.machine != "dead" and not S.cogFixed:
			audio.squeak(1.0 / (1.0 + cam.global_position.distance_to(Vector3(0, 4.45, 0)) * 0.25))

var _m_amp := 0.0015
var _m_break := 0.0
var _m_gears := 1.0
var _m_v := [0.0, 0.0, 0.0, 0.0]         # how fast the Harrow is being led: across, its two tilts, up and down
func _machine(dt: float) -> void:
	var breaking: bool = S.machine == "breaking"
	var running: bool = S.machine == "running" or breaking
	var broken: bool = S.machine == "dead"
	# The machine's states come on and go off over a second or so: its shaking grows and dies down, its cogs run up
	# and run down. (They switched in one frame: the Designer's shake stopped dead, the cogs stood still at once.)
	_m_amp = lerpf(_m_amp, 0.028 if breaking else (0.0045 if running else 0.0015), 1.0 - exp(-dt * 2.5))
	_m_break = lerpf(_m_break, 1.0 if breaking else 0.0, 1.0 - exp(-dt * 2.5))
	_m_gears = lerpf(_m_gears, 0.0 if broken else (4.0 if breaking else (1.6 if running else 1.0)), 1.0 - exp(-dt * (3.0 if broken else 1.8)))
	var amp := _m_amp
	var ph = S.prepHarrow
	var h := app.harrow
	# The Harrow is led to where it should be, gathering way and losing it: a heavy frame on screws. (Steered, it
	# was put at each mark as the wheel passed a notch: 13 cm in a frame.)
	var lead := 0.26 if ph else 0.7
	var d := U.damp(harrow_x, ph.x if ph else 0.0, _m_v[0], lead, dt); harrow_x = d[0]; _m_v[0] = d[1]
	h.position.x = harrow_x + sin(t * 41.0) * amp + sin(t * 13.0) * 0.02 * _m_break
	d = U.damp(harrow_tx, ph.tx if ph else 0.0, _m_v[1], lead * 0.8, dt); harrow_tx = d[0]; _m_v[1] = d[1]
	d = U.damp(harrow_tz, ph.tz if ph else 0.0, _m_v[2], lead * 0.8, dt); harrow_tz = d[0]; _m_v[2] = d[1]
	h.rotation.z = harrow_x * 0.35 - harrow_tx * 0.03; h.rotation.x = harrow_tz * 0.03
	var hy: float = ph.y if ph else (1.52 if (breaking or broken) else (1.68 if running else 2.2))
	d = U.damp(h.position.y, hy, _m_v[3], 0.55 if breaking else (0.3 if ph else 1.3), dt); h.position.y = d[0]; _m_v[3] = d[1]
	app.designer.position.x = (sin(t * 33.0) * 0.012 + sin(t * 7.3) * 0.008) * _m_break
	update_cogs(dt)
	for r in app.ribbons:
		var bot := h.position.y + 0.14; var top := 4.0
		r.scale.y = top - bot; r.position.y = (top + bot) / 2
	app.update_harrow_cables()
	app.cotton.position.y = 0.97 + sin(t * 53.0) * amp * 0.6
	if running: lying.position.y = 1.13 + sin(t * 53.0) * amp * 0.6
	if _m_gears > 0.001:
		for g in app.gears:
			if not g.loose: g.g.rotation.z += g.speed * dt * _m_gears

func _characters(dt: float) -> void:
	var Of: Character = chars.officer; var Cn: Character = chars.condemned; var Sd: Character = chars.soldier
	for character in chars.values():
		character.update_visual_distance(cam.global_position)
	var _t1 := Time.get_ticks_usec()
	officer.update(dt)
	_row_boat(dt)
	prof["c_upd"] = prof.get("c_upd", 0) + Time.get_ticks_usec() - _t1; _t1 = Time.get_ticks_usec()
	officer.update_face(dt, audio.mouth)
	prof["c_oface"] = prof.get("c_oface", 0) + Time.get_ticks_usec() - _t1; _t1 = Time.get_ticks_usec()
	var cam_p := cam.global_position
	if not Cn.lying:
		var avert: bool = S.complicity >= 3 or S.nodded == false
		if target_key == "condemned":
			if avert: Cn.look_rest(-0.5, 0.05, dt)
			else: Cn.look_at_point(cam_p, 1.2, 0.07, dt)
		else:
			# he follows your gaze, but only along the ground: he does not crane round at the sky
			var gz: Vector3 = gaze
			gz.y = minf(gz.y, 2.2)
			Cn.look_at_point(Of.head_pos() if S.nodded == false else gz, 0.9, 0.035, dt)
		Cn.eye_target = cam_p if (target_key == "condemned" and not avert) else (Of.head_pos() if S.nodded == false else gaze)
	Cn.update_face(dt, null if Cn.lying else ({"browUp": 0.75, "browOuter": 0.25} if (target_key == "condemned" and not (S.complicity >= 3 or S.nodded == false)) else null))
	Sd.look_rest(-0.45 if Cn.lying else -0.35, 0.04, dt)
	Sd.update_face(dt)
	# the Soldier, half asleep in the heat, now and then yawns or scratches his head
	if not S.followers and not Sd.lying:
		soldier_idle_t -= dt
		if soldier_idle_t <= 0:
			var choice: String = ["idle_yawn", "idle_scratch", "breathe", "breathe"][randi() % 4]
			Sd.play(choice, 0.6)
			soldier_idle_t = (Character.LIB.get_animation(choice).length if choice != "breathe" else 8.0 + randf() * 8.0)
		if not Cn.lying:
			condemned_idle_t -= dt
			if condemned_idle_t <= 0:
				var cc: String = ["sad", "idle_nervous", "sad"][randi() % 3]
				Cn.play(cc, 0.8)
				condemned_idle_t = 10.0 + randf() * 12.0
	if S.followers: update_followers(dt)
	for k in ["soldier", "condemned"]:
		var c: Character = chars[k]
		if not c.lying:
			COLLIDE[k].x = c.position.x; COLLIDE[k].z = c.position.z
	for k in ["w2", "w3", "w1"]:
		var w: Character = chars[k]
		if Vector2(w.position.x - cam_p.x, w.position.z - cam_p.z).length() < 7: w.look_at_point(cam_p, 1.0, 0.05, dt)
		else: w.look_rest(-0.1, 0.04, dt)
		w.eye_target = cam_p
		w.update_face(dt)
	prof["c_others"] = prof.get("c_others", 0) + Time.get_ticks_usec() - _t1; _t1 = Time.get_ticks_usec()
	_update_chains(dt)          # (every frame: at every other one it stepped along behind their hands)
	prof["c_chain"] = prof.get("c_chain", 0) + Time.get_ticks_usec() - _t1; _t1 = Time.get_ticks_usec()
	_update_cuffs()

func _update_cuffs() -> void:
	var Cn: Character = chars.condemned
	for i in app.cuffs.size():
		var on: bool = Cn.lying and app.straps[i].band.visible
		for c in app.cuffs[i]:
			c.g.visible = on
			if not on: continue
			var a := Cn.bone_world(c.a); var b := Cn.bone_world(c.b)
			var p := a.lerp(b, 0.3) if i == 2 else b.lerp(a, 0.1)
			var d := (b - a).normalized()
			var x := Vector3.UP.cross(d).normalized()
			var y := d.cross(x)
			c.g.global_transform = Transform3D(Basis(x, y, d), p)

## a point where the chain hangs free: it follows where it should hang, late, and swings a little past it
var _chain_sw := {}
func _hung(id: int, to: Vector3, dt: float) -> Vector3:
	if not _chain_sw.has(id) or (_chain_sw[id].p as Vector3).distance_to(to) > 0.6:
		_chain_sw[id] = {"p": to, "v": Vector3.ZERO}; return to
	var st: Dictionary = _chain_sw[id]
	var n := maxi(1, int(ceil(dt / 0.012))); var hs := dt / maxf(n, 1)
	for i in n:
		st.v += ((to - st.p) * 75.0 - st.v * 5.0) * hs          # (about 1.4 swings a second, dying away in three or four)
		st.p += st.v * hs
	if to.y < 0.1: st.p.y = to.y                                 # (lying on the sand: dragged, not bounced)
	return st.p

func _update_chains(dt := 0.016) -> void:
	var C: Character = chars.condemned; var Sd: Character = chars.soldier
	if C.lying or S.unchained or C.global_position.distance_squared_to(cam.global_position) > 1600.0:
		chain_mesh.visible = false; return
	chain_mesh.visible = true
	var hand := Sd.bone_world("Bip01 R Hand")
	var wl := C.bone_world("Bip01 L Hand"); var wr := C.bone_world("Bip01 R Hand"); var neck := C.bone_world("Bip01 Neck")
	var al := C.bone_world("Bip01 L Foot"); var ar := C.bone_world("Bip01 R Foot")
	al.y = 0.07; ar.y = 0.07
	var wrists := wl.lerp(wr, 0.5); var ankles := al.lerp(ar, 0.5)
	var curves := [
		[[wl, _hung(0, wrists + Vector3(0, -0.08, 0), dt), wr], 0.009],
		[[al, Vector3(ankles.x, 0.04, ankles.z), ar], 0.009],
		[[neck, _hung(1, neck.lerp(wrists, 0.5) + Vector3(0, -0.04, 0.06), dt), wrists], 0.01],
		[[wrists, _hung(2, wrists.lerp(ankles, 0.5) + Vector3(0, 0, 0.12), dt), ankles], 0.01]]
	var mid := wrists.lerp(hand, 0.5); mid.y = 0.05
	var m1 := wrists.lerp(mid, 0.5); m1.y = 0.3
	var m2 := hand.lerp(mid, 0.5); m2.y = 0.35
	mid = _hung(3, mid, dt); m1 = _hung(4, m1, dt); m2 = _hung(5, m2, dt)
	curves.append([[wrists, m1, mid, m2, hand], 0.014])
	chain_mesh.update_curves(curves)

## the boatman rows: the stroke drives the oars, his hands stay on the grips
var row_phase := 0.0
var row_amt := 0.0
var row_dip := 0.0
var _boat_y := 1e9
var _boatman_y := 0.0
func _row_boat(dt: float) -> void:
	var rowing: bool = S.inBoat > 0.0
	var bm: Character = chars.w1
	var k := minf(1.0, dt * 2.5)
	row_phase += dt * (2.5 if rowing else 0.0)
	row_amt += ((1.0 if rowing else 0.0) - row_amt) * k
	var r := row_amt
	var sweep := 1.5 * (1.0 - r) + sin(row_phase) * 0.55 * r
	# (the blades go in for the pull and come out for the return: lowered and raised, not switched between two heights)
	var dip := -0.06 * (1.0 - r) + lerpf(-0.16, -0.33, U.ss(-0.45, 0.45, cos(row_phase))) * r
	row_dip += (dip - row_dip) * (1.0 - exp(-dt * 9.0))
	for o in colony.oars:
		o.pivot.rotation.y = o.s * sweep; o.pivot.rotation.z = o.s * row_dip
	if bm.position.distance_to(cam.global_position) > 40:
		bm.modify_cb = Callable()
		return
	# He sits on a thwart a hand's breadth above the boards, so his legs reach forward and his feet rest on them (the
	# sitting clip is for a chair: with it alone his shins went down through the boards into the sea). His hands go
	# to the oars once he rows.
	bm.modify_cb = func(c: Character, _d: float):
		var ahead := Vector3(sin(c.rotation.y), 0, cos(c.rotation.y)); var across := Vector3(ahead.z, 0, -ahead.x)
		for sd in ["L", "R"]:
			var foot: Vector3 = c.global_position + ahead * 0.52 + across * (0.13 if sd == "L" else -0.13)
			foot.y = colony.boat.global_position.y + Colony.BOARDS_Y + 0.11
			c._leg_ik(sd, foot, ahead)
		if r >= 0.02:
			for o in colony.oars: c.ik("R" if o.s > 0 else "L", o.hand.global_position, r, 0.25)

# =====================================================================================================
# jumping straight to a scene (for screenshots and testing), and taking the shot
# =====================================================================================================

func _jump(stage: String) -> void:
	match stage:
		"seated":
			S.stage = "seated"; sit(); officer.mode = "stand"; chars.officer.position = Vector3(0.95, 0, 3.2)
		"tour":
			S.stage = "tourBed"; officer.mode = "stand"; chars.officer.position = Vector3(1.2, 0, 1.9)
		"begun":
			S.stage = "begun"; prep_lay(); for i in 3: app.strap_state(i, "chain" if i == 2 else "closed")
			S.cogFixed = true; begin_procedure(false)
		"town":
			S.stage = "town"; S.townOpen = true
		"straps", "battery", "gears", "steer":
			S.prep = {"straps": 0}; prep_lay()
			for i in 3: app.strap_state(i, "open")
			S.prepHarrow = Puzzles.harrow_at(0, 2, 3, -1)
			var m := {"straps": "prepStraps", "battery": "prepBattery", "gears": "prepGears", "steer": "prepHarrow"}
			S.stage = m[stage]
			if stage == "gears": player.up = true
			set_stage(S.stage)
			await get_tree().create_timer(0.5).timeout
			match stage:
				"straps":
					if not Array(OS.get_cmdline_user_args()).any(func(x: String): return x.begins_with("--bedtest")): puzzles.straps_panel()
				"battery": puzzles.battery_panel()
				"gears": puzzles.gear_panel()
				"steer": puzzles.steer_panel()
	set_stage(S.stage)

## --bench: hold the view, then switch expensive features off one at a time and print the frame time of each
var _bench := []
var _bench_i := -1
var _bench_t := 0.0
var _bench_n := 0
var _bench_base := 0.0
func _bench_step(dt: float) -> void:
	if _bench.is_empty():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var vp := get_viewport()
		var rocks: Array = colony.cliffs + colony.town_cliffs
		var mms := colony.find_children("*", "MultiMeshInstance3D", true, false)
		var heads := []
		for k in chars: if chars[k].mh: heads.append(chars[k].mh)
		_bench = [
			["baseline", func(): pass],
			["no SSR", func(): atmos.env.ssr_enabled = false],
			["no volumetric fog", func(): atmos.env.volumetric_fog_enabled = false],
			["no SSAO", func(): atmos.env.ssao_enabled = false],
			["no glow", func(): atmos.env.glow_enabled = false],
			["no DOF", func(): atmos.cam_attr.dof_blur_far_enabled = false],
			["no post shader", func(): post_mat.shader = null],
			["no particles", func(): dust.visible = false; drift.visible = false],
			["sun shadow 2 splits", func(): atmos.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS],
			["soft shadows low", func(): RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)],
			["shadow distance 60", func(): atmos.sun.directional_shadow_max_distance = 60.0],
			["mesh LOD threshold x2", func(): vp.mesh_lod_threshold *= 2.0],
			["no scanned cliffs", func(): for r in rocks: r.visible = false],
			["no scatter multimeshes", func(): for m in mms: m.visible = false],
			["no MetaHuman heads", func(): for h in heads: h.visible = false],
			["no characters", func(): for k in chars: chars[k].visible = false],
			["no machine", func(): app.visible = false],
		]
		_bench_i = 0; _bench_t = -2.0; _bench_n = 0
		return
	_bench_t += dt
	if _bench_t < 0.0: return   # settle
	_bench_n += 1
	if _bench_t >= 3.0:
		var ms := _bench_t / _bench_n * 1000.0
		if _bench_i == 0: _bench_base = ms
		print("[bench] %-24s %6.1f ms  (%5.1f fps)  %+6.1f ms vs baseline" % [_bench[_bench_i][0], ms, 1000.0 / ms, ms - _bench_base])
		_bench_i += 1
		if _bench_i >= _bench.size():
			get_tree().quit(); return
		_bench[_bench_i][1].call()
		_bench_t = -1.0; _bench_n = 0

## --shots=PREFIX|frame@x,eye,z,yaw,pitch;frame@...  several screenshots from one run, then quit (PREFIX_0.png, ...)
var _multi := []
var _multi_prefix := ""
func _multishot() -> void:
	if _multi.is_empty():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots="):
				var parts := a.substr(8).split("|")
				_multi_prefix = parts[0]
				for spec in parts[1].split(";"):
					var fs := spec.split("@")
					var c := Array(fs[1].split(",")).map(func(x): return float(x))
					_multi.append({"f": int(fs[0]), "cam": c})
		if _multi.is_empty(): return
	for i in _multi.size():
		var e: Dictionary = _multi[i]
		if frames == e.f - 20:
			player.seated = false; player.pos = Vector3(e.cam[0], 0, e.cam[2]); player.eye = e.cam[1]; player.yaw = e.cam[3]; player.pitch = e.cam[4]
		if frames == e.f:
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [_multi_prefix, i])
			print("saved ", _multi_prefix, "_", i)
			if i == _multi.size() - 1: get_tree().quit()

func _shot() -> void:
	frames += 1
	if frames == 5:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--cliffhide="):   # testing: hide these rock faces (comma-separated numbers)
				for n in a.substr(12).split(","): colony.cliffs[int(n)].visible = false
			if a.begins_with("--childhide="):   # testing: hide these children of the colony (comma-separated indices)
				for n in a.substr(12).split(","): (colony.get_child(int(n)) as Node3D).visible = false
	_multishot()
	if "--bench" in OS.get_cmdline_user_args() and frames > 60: _bench_step(get_process_delta_time())
	if shot_path == "": return
	if frames == 2: RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if frames % 30 == 0:
		for k in prof: prof[k] = int(prof[k] / 30.0)
		var vr := get_viewport().get_viewport_rid()
		print("frame ", frames, " fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" process_ms ", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000, 0.1),
			" gpu_ms ", snappedf(RenderingServer.viewport_get_measured_render_time_gpu(vr), 0.1),
			" prof ", prof, " cpu_render_ms ", snappedf(RenderingServer.viewport_get_measured_render_time_cpu(vr) + RenderingServer.get_frame_setup_time_cpu(), 0.1))
	if frames == shot_frames:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--cliffdump"):   # testing: which rock faces are where on screen
				for i in colony.cliffs.size():
					var c: MeshInstance3D = colony.cliffs[i]
					var w: Vector3 = c.global_transform * c.mesh.get_aabb().get_center()
					if not cam.is_position_behind(w):
						var sp := cam.unproject_position(w)
						if Rect2(Vector2(-700, -500), get_viewport().get_visible_rect().size + Vector2(1400, 1000)).has_point(sp): print("[cliff] ", i, " screen ", sp.round(), " at ", c.global_position.snapped(Vector3.ONE * 0.1), " scale ", snappedf(c.scale.x, 0.01), " dist ", snappedf(cam.global_position.distance_to(w), 0.1))
		for a in OS.get_cmdline_user_args():
			if a == "--childdump":   # testing: the colony's other meshes near the top-left of the view
				for i in colony.get_child_count():
					var c := colony.get_child(i) as MeshInstance3D
					if c == null or c in colony.cliffs or c.mesh == null or not c.visible: continue
					var w: Vector3 = c.global_transform * c.mesh.get_aabb().get_center()
					if cam.is_position_behind(w) or cam.global_position.distance_to(w) > 45.0: continue
					var sp := cam.unproject_position(w)
					if sp.x > -500 and sp.x < 330 and sp.y > -300 and sp.y < 420: print("[child] ", i, " screen ", sp.round(), " at ", c.global_position.snapped(Vector3.ONE * 0.1), " scale ", c.scale.snapped(Vector3.ONE * 0.01), " rot ", c.rotation.snapped(Vector3.ONE * 0.01))
		get_viewport().get_texture().get_image().save_png(shot_path)
		print("saved ", shot_path)
		get_tree().quit()

# =====================================================================================================
# autopilot: plays the whole story through, answering every question, to catch errors (run with --autotest)
# =====================================================================================================

var _auto_choice := {}
## --autotest plays the whole story fast; add --watch to play it at 2x, letting each line finish typing and hold a
## moment, so a recording (--write-movie) shows the game as a player would see it
var _watch_hold := 0.0
func _autotest() -> void:
	var watch := "--watch" in OS.get_cmdline_user_args()
	Engine.time_scale = 2.0 if watch else 6.0
	begin_game()
	var log_stage := ""
	var step := 0
	var deadline := 12000 if watch else 1200
	# --autoshots=PREFIX: a picture a moment after every change of stage and every 20 s of story between, to look
	# the whole game over by eye (run it with a window, off-screen: --position 6000,4000)
	var shots_to := ""; var shot_n := 0; var since := 0; var due := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshots="): shots_to = a.substr(12)
	# --inworld: the repairs are opened on the machine itself, as a player meets them, and each is left open for a
	# couple of seconds of story before it is solved, so its models, camera and words all get built and shown
	var inworld := "--inworld" in OS.get_cmdline_user_args(); var work_wait := 0
	while deadline > 0:
		deadline -= 1
		await get_tree().create_timer(0.25).timeout
		if shots_to != "":
			since += 1
			if S.stage != log_stage: due = 5
			elif due > 0: due -= 1
			if inworld and work_wait == 9: due = 0             # (the repair, just before it is solved)
			if due == 0 or since >= 48:
				due = -1; since = 0; shot_n += 1
				var img := get_viewport().get_texture().get_image(); img.resize(960, 600, Image.INTERPOLATE_BILINEAR)
				img.save_jpg("%s%03d_%s.jpg" % [shots_to, shot_n, S.stage], 0.85)
		if S.stage != log_stage:
			log_stage = S.stage; print("[auto] stage -> ", S.stage, "  t=", snappedf(t, 0.1), " complicity=", S.complicity)
		if ended:
			print("[auto] ended: ", ui.end_title.text); print(summary()); break
		if ui.drawings.visible:
			ui.dv_zoom(3.5); close_drawings(); continue
		if ui.stone.visible:
			ui.stone_closed.emit(); continue
		if ui.puzzle_host.visible:
			if inworld:
				work_wait += 1
				if work_wait < 10: continue
				work_wait = 0
			puzzles.autosolve(); continue
		if D.active:
			if watch:
				if D.typing:
					if "--diag" in OS.get_cmdline_user_args(): print("[diag] typing shown=", int(D.shown), "/", D.cur.text.length(), " rate=", snappedf(D.rate, 0.1), " who=", D.cur.who, " text=", D.cur.text.substr(0, 40), " ts=", Engine.time_scale)
					continue
				_watch_hold += 0.25
				if _watch_hold < 1.25: continue
				_watch_hold = 0.0
			if D.typing: next()
			elif D.choosing:
				var pick := 0
				if D.cur.text.begins_with("So. You have seen it working"): pick = 0
				choose(pick)
			else: next()
			continue
		match S.stage:
			"arrive": player.pos = Vector3(1.5, 0, 6.0)
			"greeted": act("chair")
			"tourBed": act("bed")
			"tourDesigner": act("designer")
			"tourHarrow": act("harrow")
			"begun": act("officer")
			"town": player.pos = Vector3(Terrain.tea_x() + 2.6, 0, Terrain.TEA_Z - 1.2); player.yaw = PI / 2
			"teahouse": act("workers")
			"grave": act("grave")
			"harbour": player.pos = Vector3(colony.px, 0, 90); act("boat")
			_:
				if puzzles.has_method("auto_step"): puzzles.auto_step()
	print("[auto] finished at stage ", S.stage)
	get_tree().quit()

# Preferences are independent of story progress; testing never overwrites a player's settings.
func _preferences_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--prefs="): return arg.substr(8)
	return "user://preferences.cfg"

func _load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_preferences_path()) != OK: return
	for key in PREF_DEFAULTS:
		var value: Variant = cfg.get_value("player", key, PREF_DEFAULTS[key])
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]: continue
		var maximum := 3 if key == "quality" else (2 if key == "sensitivity" else 1)
		preferences[key] = clampi(int(value), 0, maximum)

func _save_preferences() -> void:
	if shot_path != "" or "--autotest" in OS.get_cmdline_user_args(): return
	var cfg := ConfigFile.new()
	for key in preferences: cfg.set_value("player", key, preferences[key])
	var err := cfg.save(_preferences_path())
	if err != OK: push_warning("Could not save player preferences: " + error_string(err))

func _apply_preferences() -> void:
	audio.set_sound(int(preferences.sound) == 1)
	audio.voice_on = int(preferences.voice) == 1
	if not audio.voice_on: audio.stop_voice()
	mouse_sensitivity = [0.0013, 0.0022, 0.0034][int(preferences.sensitivity)]
	steady_camera = int(preferences.steady_camera) == 1
	if shot_path == "" and DisplayServer.get_name() != "headless":
		var desired := DisplayServer.WINDOW_MODE_FULLSCREEN if int(preferences.fullscreen) == 1 else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != desired: DisplayServer.window_set_mode(desired)
	ui.sync_preferences(preferences)

func _change_preference(key: String, value: Variant) -> void:
	if not PREF_DEFAULTS.has(key): return
	preferences[key] = value
	if key == "quality": atmos.apply_quality(int(value))
	_apply_preferences(); _update_toggles(); _save_preferences()
