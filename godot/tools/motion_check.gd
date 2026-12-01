extends SceneTree
## Movement and clothing checks, away from the valley. Each character is taken through every clip, and through the
## states the story puts him in (lying on the Bed, the Officer in his shirt, an arm reaching, the head turned); at
## each thirtieth of a second the tool
##   measures the joints as they are shown, after the look, posture and wrist work: how far the elbows and knees
##     are bent and which way, the wrists, whether an arm is inside the trunk or a hand inside a thigh, where the
##     ankles are, and how far any bone turns from one sample to the next (a jump is a pop);
##   and, a few times a second,
##   measures the fitted clothes: how far the cloth is stretched or crushed against the shape it was fitted in;
##   renders the figure from four sides in flat colours (skin red, coat blue, trousers green, head yellow, and the
##     INSIDE of any surface magenta), for tools/motion_report.py to read: magenta is a hole or a gap you can see
##     into, a speck of one colour ringed by another is one layer pricking through the other.
##
##   Godot --path . --position 6000,4000 -s tools/motion_check.gd -- --out=DIR [--keys=officer,soldier]
##         [--clips=idle,walk] [--lit] [--big] [--nolod] [--cam=SIZE,HEIGHT]
##   python3 tools/motion_report.py DIR
##
## --lit renders the same views with the real materials in plain light instead (to look at what was flagged);
## --big makes each view 480x720; --cam=1.2,1.3 shows 1.2 m of him centred 1.3 m up; --nolod draws every mesh at full
## detail whatever its size on screen. The walking itself (feet that slide or float) is the gait test's: --gaittest.
const LIMBS := ["Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head",
	"Bip01 L Clavicle", "Bip01 L UpperArm", "Bip01 L Forearm", "Bip01 L Hand", "Bip01 R Clavicle", "Bip01 R UpperArm", "Bip01 R Forearm", "Bip01 R Hand",
	"Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot"]
const HEADER := "key,state,clip,frame,t,loop,eL,eLx,eLy,eLz,eR,eRx,eRy,eRz,kL,kLx,kLy,kLz,kR,kRx,kRy,kRz,wL,wR,inL,inR,thL,thR,aL,aR,step,stepBone,sHi,sLo,sMax,sMin,shot"

var out := ""
var keys := ["officer", "soldier", "condemned", "w1", "w2", "w3"]
var only_clips := []
var lit := false
var nolod := false           # every mesh at its full detail whatever its size on screen
var cam_size := 2.3
var cam_y := 1.03
var VW := 320
var VH := 480
var views: Array[SubViewport] = []
var G := []                  # every bone's pose in the skeleton's space, as shown (taken inside the pose modifier)
var wrist := {"L": 0.0, "R": 0.0}
var captured := 0
var cur_ik = null            # [side, direction from the shoulder] while an arm is made to reach
var csv: FileAccess
var _sh: Shader
var _gone: ShaderMaterial
# the fitted garment of the character in hand
var cloth_bone := []         # skin bind -> bone
var cloth_pose := []         # skin bind -> bind pose
var cloth_v := {}            # surface -> vertices, bones, weights, weights per vertex
var cloth_edges := []        # [surface, a, b, rest length]
var cloth_gone := {}         # surface -> taken off

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--keys="): keys = Array(a.substr(7).split(","))
		if a.begins_with("--clips="): only_clips = Array(a.substr(8).split(","))
		if a == "--lit": lit = true
		if a == "--big": VW = 480; VH = 720
		if a == "--nolod": nolod = true
		if a.begins_with("--cam="):            # --cam=SIZE,HEIGHT: how many metres each view shows, and the height it is centred on
			var p := a.substr(6).split(","); cam_size = float(p[0]); cam_y = float(p[1])
	if out == "":
		print("give --out=DIR"); quit(1); return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.32, 0.34) if lit else Color(0, 0, 0)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX if lit else Environment.TONE_MAPPER_LINEAR
	if lit:
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.75, 0.78); env.environment.ambient_light_energy = 0.9
		var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 25, 0); sun.light_energy = 1.4; root.add_child(sun)
		var back := DirectionalLight3D.new(); back.rotation_degrees = Vector3(-25, 205, 0); back.light_energy = 0.9; root.add_child(back)
	root.add_child(env)
	for i in 4:
		var sv := SubViewport.new(); sv.size = Vector2i(VW, VH); sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sv.msaa_3d = Viewport.MSAA_4X if lit else Viewport.MSAA_DISABLED
		if nolod: sv.mesh_lod_threshold = 0.0
		root.add_child(sv)
		var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = cam_size; cam.near = 0.1; cam.far = 20.0
		sv.add_child(cam)
		var a := i * PI / 2.0        # front, his left, behind, his right
		cam.look_at_from_position(Vector3(sin(a) * 5.0, cam_y, cos(a) * 5.0), Vector3(0, cam_y, 0))
		cam.current = true
		views.append(sv)
	Character.load_library()
	csv = FileAccess.open(out + "/samples.csv", FileAccess.WRITE)
	csv.store_line(HEADER)
	for key in keys:
		print("[motion] ", key)
		var c := Character.new(); root.add_child(c); c.setup(key)
		c.legs_on = false
		c.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		c.modify_cb = _capture
		_cloth_setup(c)
		await _states(c, "worn")
		if key == "officer":
			# as the game strips him: the tunic off, the trousers and belt on, the whole body back under the shirt
			c.stripped = true; c.remove_garment()
			if c.body_mat and ResourceLoader.exists("res://assets/chars/officer_shirt.jpg"): c.body_mat.albedo_texture = load("res://assets/chars/officer_shirt.jpg")
			await _states(c, "shirt")
		c.queue_free(); await process_frame
	csv.close()
	print("[motion] done: ", out)
	quit()

func _states(c: Character, state: String) -> void:
	_cloth_state(c)
	if not lit: _flag(c)
	for clip in Character.ANIMS:
		if only_clips.is_empty() or clip in only_clips: await _clip(c, state, clip)
	if c.key in ["officer", "condemned"] and (only_clips.is_empty() or "lying" in only_clips):
		c.lying = true; c.cur = ""
		await _clip(c, state, "breathe", "lying")
		c.lying = false
	if only_clips.is_empty() or "poses" in only_clips: await _poses(c, state)

## one clip from end to end, a sample every thirtieth of a second
func _clip(c: Character, state: String, clip: String, label := "") -> void:
	var an := c.anim.get_animation(clip)
	var n := maxi(2, int(ceil(an.length * 30.0)))
	var looped := an.loop_mode != Animation.LOOP_NONE
	var shots := clampi(int(an.length / 0.25), 6, 14)
	var every := maxi(1, int(round(float(n) / shots)))
	c.cur = ""; c.play(clip, 0.0)
	var prev := []; var first := []
	for f in n:
		var t := minf(f / 30.0, an.length - 0.001)
		c.anim.seek(t, true)
		await _posed()
		var row := _measure(c, prev)
		if f == 0: first = prev.duplicate()
		var shot := ""
		var st := ["", "", "", ""]
		if f % every == 0:
			st = _stretch()
			shot = "%s.%s.%s.%03d" % [c.key, state, label if label != "" else clip, f]
			_shoot(shot)
		_line(c.key, state, label if label != "" else clip, f, t, looped, row, st, shot)
	if looped and first.size() == prev.size() and not prev.is_empty():
		# where the clip comes round: its very end against its first sample (the last sample of the loop above can be
		# a whole thirtieth of a second short of the end, and a foot in a brisk walk turns 14 degrees in that time)
		c.anim.seek(an.length - 0.0005, true)
		await _posed()
		prev = []
		_measure(c, prev)
		var worst := 0.0; var who := ""
		for i in LIMBS.size():
			var a: float = rad_to_deg((prev[i] as Quaternion).angle_to(first[i]))
			if a > worst: worst = a; who = LIMBS[i]
		csv.store_line("%s,%s,%s,-1,-1,1,%s%.2f,%s,,,,," % [c.key, state, label if label != "" else clip, ",".repeat(24), worst, who.replace("Bip01 ", "")])

## the poses that are not a clip: an arm put out by the game's reach, and the head turned as far as the game turns it
func _poses(c: Character, state: String) -> void:
	c.cur = ""; c.play("idle", 0.0)
	var dirs := {"fwd": Vector3(0, 0, 1), "out": Vector3(0.84, 0, 0.545), "down": Vector3(0, -0.5, 0.866), "up": Vector3(0, 0.5, 0.866), "in": Vector3(-0.34, 0, 0.94)}
	for side in ["L", "R"]:
		for dn in dirs:
			var d: Vector3 = dirs[dn]
			if side == "R": d.x = -d.x          # (facing +Z, his left is +X)
			cur_ik = [side, d]
			await _pose(c, state, "reach-%s-%s" % [side, dn])
	cur_ik = null
	var looks := {"left": Vector3(3, 1.6, 1), "right": Vector3(-3, 1.6, 1), "up": Vector3(0.5, 3.2, 2), "down": Vector3(-0.5, 0.2, 1.2)}
	for ln in looks:
		for i in 60: c.look_at_point(looks[ln], 0.85, 0.2, 1.0 / 60.0)
		await _pose(c, state, "look-" + ln)
	c.look_yaw = 0.0; c.look_pitch = 0.0

func _pose(c: Character, state: String, label: String) -> void:
	c.anim.seek(0.6, true)
	await _posed()
	var row := _measure(c, [])
	var shot := "%s.%s.%s.000" % [c.key, state, label]
	_shoot(shot)
	_line(c.key, state, label, 0, 0.6, false, row, _stretch(), shot)

## wait until the pose just asked for has been through the modifier and drawn
func _posed() -> void:
	var c0 := captured
	for i in 4:
		await RenderingServer.frame_post_draw
		if captured > c0: return
	push_warning("the pose modifier did not run")

## runs inside the character's pose modifier, after its own work: the pose as it will be drawn
func _capture(ch: Character, _dt: float) -> void:
	if cur_ik != null:
		ch.ik(cur_ik[0], ch.bone_world("Bip01 %s UpperArm" % cur_ik[0]) + (cur_ik[1] as Vector3) * 0.5, 1.0)
	var sk := ch.skel
	if G.size() != sk.get_bone_count(): G.resize(sk.get_bone_count())
	for i in sk.get_bone_count(): G[i] = sk.get_bone_global_pose(i)
	for side in ["L", "R"]:
		var h: int = ch.bones.get("Bip01 %s Hand" % side, -1)
		if h < 0: continue
		var dev := sk.get_bone_rest(h).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(h)
		var ang := dev.get_angle()
		wrist[side] = rad_to_deg(TAU - ang if ang > PI else ang)
	captured += 1

func _w(c: Character, n: String) -> Transform3D:
	return c.skel.global_transform * (G[c.bones[n]] as Transform3D)

## a hinge (elbow, knee): how far it is bent from straight, in degrees, and the axis it is bent about, in the upper
## bone's own frame (the report compares that axis across everything he does: a joint bent the wrong way shows as
## the axis turned over)
func _hinge(c: Character, a: String, b: String, d: String) -> Array:
	var A := _w(c, a); var B := _w(c, b); var D := _w(c, d)
	var u := (B.origin - A.origin).normalized(); var v := (D.origin - B.origin).normalized()
	var n := u.cross(v)
	var loc := Vector3.ZERO
	if n.length() > 1e-5: loc = A.basis.orthonormalized().inverse() * n.normalized()
	return [rad_to_deg(u.angle_to(v)), loc.x, loc.y, loc.z]

## how far inside the trunk a point is: under 1 is inside (the trunk taken as an oval column from hips to neck)
func _in_trunk(p: Vector3, hips: Vector3, neck: Vector3) -> float:
	if p.y < hips.y - 0.04 or p.y > neck.y: return 9.0
	var cen := hips.lerp(neck, clampf((p.y - hips.y) / maxf(neck.y - hips.y, 0.01), 0.0, 1.0))
	return Vector2((p.x - cen.x) / 0.150, (p.z - cen.z) / 0.105).length()

func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0))

func _measure(c: Character, prev: Array) -> Array:
	var row := []
	for side in ["L", "R"]: row.append_array(_hinge(c, "Bip01 %s UpperArm" % side, "Bip01 %s Forearm" % side, "Bip01 %s Hand" % side))
	for side in ["L", "R"]: row.append_array(_hinge(c, "Bip01 %s Thigh" % side, "Bip01 %s Calf" % side, "Bip01 %s Foot" % side))
	row.append(wrist.L); row.append(wrist.R)
	var hips := _w(c, "Bip01 Pelvis").origin; var neck := _w(c, "Bip01 Neck").origin
	var thighs := []
	for side in ["L", "R"]: thighs.append([_w(c, "Bip01 %s Thigh" % side).origin, _w(c, "Bip01 %s Calf" % side).origin])
	var inside := []; var thigh := []
	for side in ["L", "R"]:
		var e := _w(c, "Bip01 %s Forearm" % side).origin; var wr := _w(c, "Bip01 %s Hand" % side).origin
		var kn := wr + (wr - e).normalized() * 0.08
		var fb := "Bip01 %s Finger2" % side
		if c.bones.has(fb): kn = _w(c, fb).origin
		inside.append(minf(_in_trunk(e.lerp(wr, 0.5), hips, neck), minf(_in_trunk(wr, hips, neck), _in_trunk(kn, hips, neck))))
		var d := 9.0
		for th in thighs:
			d = minf(d, minf(_seg_dist(wr, th[0], th[1]), _seg_dist(kn, th[0], th[1])))
		thigh.append(d)
	row.append_array(inside); row.append_array(thigh)
	row.append(_w(c, "Bip01 L Foot").origin.y); row.append(_w(c, "Bip01 R Foot").origin.y)
	var now := []
	for n in LIMBS: now.append(_w(c, n).basis.orthonormalized().get_rotation_quaternion())
	var worst := 0.0; var who := ""
	if prev.size() == now.size():
		for i in now.size():
			var a: float = rad_to_deg((now[i] as Quaternion).angle_to(prev[i]))
			if a > worst: worst = a; who = LIMBS[i]
	prev.clear(); prev.append_array(now)
	row.append(worst); row.append(who.replace("Bip01 ", ""))
	return row

func _line(key: String, state: String, clip: String, f: int, t: float, looped: bool, row: Array, st: Array, shot: String) -> void:
	var parts := [key, state, clip, str(f), "%.3f" % t, "1" if looped else "0"]
	for v in row: parts.append(v if v is String else "%.3f" % v)
	for v in st: parts.append(str(v))
	parts.append(shot)
	csv.store_line(",".join(parts))

# ---------- the clothes ----------

func _cloth_setup(c: Character) -> void:
	cloth_bone.clear(); cloth_pose.clear(); cloth_v.clear(); cloth_edges.clear(); cloth_gone.clear()
	if not c.garment: return
	var m: ArrayMesh = c.garment.mesh
	var names: Array = m.get_meta("bind_names"); cloth_pose = m.get_meta("bind_poses")
	for nm in names: cloth_bone.append(c.skel.find_bone(nm))
	var total := 0
	for s in m.get_surface_count(): total += m.surface_get_array_index_len(s) / 3
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var I = arr[Mesh.ARRAY_INDEX]
		if I == null or arr[Mesh.ARRAY_BONES] == null: continue
		cloth_v[s] = [V, arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS], arr[Mesh.ARRAY_BONES].size() / V.size()]
		var tris: int = I.size() / 3
		for k in mini(tris * 3, int(2000.0 * tris / maxi(total, 1)) + 40):
			var t := rng.randi() % tris; var e := rng.randi() % 3
			var a: int = I[t * 3 + e]; var b: int = I[t * 3 + (e + 1) % 3]
			var rl := V[a].distance_to(V[b])
			if rl > 0.0005: cloth_edges.append([s, a, b, rl])
	print("[motion]   garment: %d surfaces (%s), %d edges watched" % [m.get_surface_count(), ", ".join(range(m.get_surface_count()).map(func(s): return m.surface_get_name(s))), cloth_edges.size()])

## which parts of the garment have been taken off (the game makes them invisible)
func _cloth_state(c: Character) -> void:
	cloth_gone.clear()
	if not c.garment: return
	for s in c.garment.mesh.get_surface_count():
		var ov = c.garment.get_surface_override_material(s)
		cloth_gone[s] = not c.garment.visible or (ov is StandardMaterial3D and (ov as StandardMaterial3D).albedo_color.a < 0.01)

func _skin(M: Array, s: int, i: int) -> Vector3:
	var d: Array = cloth_v[s]
	var v: Vector3 = d[0][i]; var per: int = d[3]
	var p := Vector3.ZERO
	for k in per:
		var w: float = d[2][i * per + k]
		if w > 0.0: p += ((M[d[1][i * per + k]] as Transform3D) * v) * w
	return p

## the cloth against the shape it was fitted in: the share of watched edges more than half as long again, the share
## under half their length, and the longest and shortest
func _stretch() -> Array:
	if cloth_edges.is_empty(): return ["", "", "", ""]
	var M := []
	for i in cloth_bone.size(): M.append((G[cloth_bone[i]] as Transform3D) * (cloth_pose[i] as Transform3D) if cloth_bone[i] >= 0 else Transform3D())
	var hi := 0; var lo := 0; var mx := 0.0; var mn := 9.0; var n := 0
	for e in cloth_edges:
		if cloth_gone.get(e[0], false): continue
		var r: float = _skin(M, e[0], e[1]).distance_to(_skin(M, e[0], e[2])) / e[3]
		n += 1
		if r > 1.5: hi += 1
		if r < 0.5: lo += 1
		mx = maxf(mx, r); mn = minf(mn, r)
	if n == 0: return ["", "", "", ""]
	return ["%.4f" % (float(hi) / n), "%.4f" % (float(lo) / n), "%.2f" % mx, "%.2f" % mn]

# ---------- the flat colours ----------

func _mat(col: Color, both := false) -> ShaderMaterial:
	if not _sh:
		_sh = Shader.new()
		_sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nuniform vec3 col;\nuniform float both;\nvoid fragment() {\n\tALBEDO = (FRONT_FACING || both > 0.5) ? col : vec3(1.0, 0.0, 1.0);\n}\n"
	var m := ShaderMaterial.new(); m.shader = _sh
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b)); m.set_shader_parameter("both", 1.0 if both else 0.0)
	return m

func _flag(c: Character) -> void:
	if not _gone:
		var sh := Shader.new(); sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() {\n\tdiscard;\n}\n"
		_gone = ShaderMaterial.new(); _gone.shader = sh
	for n in c.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if c.mh and (mi == c.mh or c.mh.is_ancestor_of(mi)):
			mi.material_override = _mat(Color(1, 1, 0), true)      # the head and its hair: not judged here
		elif mi == c.garment:
			for s in mi.mesh.get_surface_count():
				var nm: String = mi.mesh.surface_get_name(s).to_lower()
				mi.set_surface_override_material(s, _gone if cloth_gone.get(s, false) else _mat(Color(0, 1, 0) if nm.contains("trousers") else Color(0, 0, 1)))
		else:
			mi.material_override = _mat(Color(1, 0, 0))

func _shoot(name: String) -> void:
	var sheet := Image.create(VW * 4, VH, false, Image.FORMAT_RGB8)
	for i in 4:
		var im := views[i].get_texture().get_image(); im.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(0, 0, VW, VH), Vector2i(i * VW, 0))
	sheet.save_png(out + "/" + name + ".png")
