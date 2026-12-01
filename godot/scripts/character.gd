class_name Character
extends Node3D
## A Rocketbox avatar: skinned mesh with ARKit facial blendshapes, a shared animation library, head and eye
## tracking, blinking, moods and expressions, and a hook for arm IK, all applied as a skeleton modifier after the
## animation has posed the body each frame.

const FILES := {
	"officer": {"fbx": "officer", "body": "officer_body", "head": "officer_head"},
	"soldier": {"fbx": "soldier", "body": "soldier_body", "head": "soldier_head"},
	"condemned": {"fbx": "condemned", "body": "condemned_body", "head": "condemned_head", "hair": "condemned_hair"},
	"w1": {"fbx": "w1", "body": "w1_body", "head": "w1_head"},
	"w2": {"fbx": "w2", "body": "w2_body", "head": "w2_head", "hair": "w2_hair"},
	"w3": {"fbx": "w3", "body": "w3_body", "head": "w3_head"},
}
const ANIMS := {"idle": "chars/a_idle", "talk": "chars/a_talk", "walk": "chars/a_walk", "sad": "chars/a_sad", "breathe": "chars/a_breathe", "sit": "chars/a_sit",
	"talk_n1": "anims/m_gestic_talk_neutral_01", "talk_n2": "anims/m_gestic_talk_neutral_02", "talk_n3": "anims/m_gestic_talk_neutral_03",
	"talk_proud": "anims/m_gestic_talk_self_assured_01", "talk_excited": "anims/m_gestic_talk_excited_01", "talk_sad": "anims/m_gestic_talk_sad_01",
	"idle2": "anims/m_idle_neutral_02", "idle_dust": "anims/m_idle_dust_01", "idle_look": "anims/m_idle_look_around_01", "idle_yawn": "anims/m_idle_yawn_01",
	"idle_scratch": "anims/m_idle_scratch_head_01", "idle_wait": "anims/m_idle_waiting_01", "idle_nervous": "anims/m_idle_nervous_01", "idle_nervous2": "anims/m_idle_nervous_02",
	# more of the Rocketbox set: a brisk walk, a run, setting off and coming to a stop, and a quarter turn each way
	# ("walk" itself is that set's slow walk, m_walk_slow_01)
	"walk_fast": "anims/m_walk_fast_01", "run": "anims/m_run_slow_01", "walk_start": "anims/m_walk_start", "walk_stop": "anims/m_walk_stop",
	"turn_l": "anims/m_turn_left_90", "turn_r": "anims/m_turn_right_90"}
## the clips that carry someone along, slowest first; each plays on the spot and the game moves the character
const LOCO := ["walk", "walk_fast", "run"]
const ONE_SHOT := ["walk_start", "walk_stop", "turn_l", "turn_r"]
## where in each of those the left foot comes down, as a fraction of the clip (measured with tools/clip_measure.gd),
## so that changing from one to another keeps the feet in step
const LEFT_STRIKE := {"walk": 0.27, "walk_fast": 0.73, "run": 0.81}
static var CLIP_MPS := {}        # each travelling clip's own speed, metres a second
static var CLIP_PROFILE := {}    # walk_start, walk_stop: speed through the clip, 17 samples
static var CLIP_TRAVEL := {}     # ... and how far each carries him
static var CLIP_YAW := {}        # turn_l, turn_r: how much of the turn is done through the clip, 33 samples from 0 to 1
const FACE := {
	"smile": ["AK_44_MouthSmileLeft", "AK_45_MouthSmileRight"], "frown": ["AK_30_MouthFrownLeft", "AK_31_MouthFrownRight"],
	"browUp": ["AK_03_BrowInnerUp"], "browOuter": ["AK_04_BrowOuterUpLeft", "AK_05_BrowOuterUpRight"], "browDown": ["AK_01_BrowDownLeft", "AK_02_BrowDownRight"],
	"blink": ["AK_09_EyeBlinkLeft", "AK_10_EyeBlinkRight"], "squint": ["AK_07_CheekSquintLeft", "AK_08_CheekSquintRight"], "eyeSquint": ["AK_19_EyeSquintLeft", "AK_20_EyeSquintRight"],
	"jaw": ["AK_25_JawOpen"], "aa": ["AA_VI_10_aa"], "oh": ["AA_VI_13_O"], "lookDown": ["AK_11_EyeLookDownLeft", "AK_12_EyeLookDownRight"],
	"press": ["AK_36_MouthPressLeft", "AK_37_MouthPressRight"], "shrugLower": ["AK_42_MouthShrugLower"],
	"wide": ["AK_21_EyeWideLeft", "AK_22_EyeWideRight"], "sneerL": ["AK_50_NoseSneerLeft"], "upperUpL": ["AK_48_MouthUpperUpLeft"], "dimpleL": ["AK_28_MouthDimpleLeft"],
	"upperUpR": ["AK_49_MouthUpperUpRight"], "lowerDown": ["AK_34_MouthLowerDownLeft", "AK_35_MouthLowerDownRight"], "stretch": ["AK_46_MouthStretchLeft", "AK_47_MouthStretchRight"], "dimpleR": ["AK_29_MouthDimpleRight"], "shrugUpper": ["AK_43_MouthShrugUpper"],
}
const SCALE := 1.04

static var LIB: AnimationLibrary
static var WALK_MPS := 0.86      # how fast the walk clip's feet travel, measured from its root motion

var key := ""
var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var face_mesh: MeshInstance3D
var meshes: Array[MeshInstance3D] = []
var bones := {}
var blend := {}            # FACE key -> blend shape indices
var look_yaw := 0.0
var look_pitch := 0.0
var face := {}
var mood := {}
var face_extra = null      # set each frame: Dictionary of extra weights, or null
var blink_t := 1.0
var blink_phase := 0.0
var lying := false
var stripped := false
var cur := ""
var proxy: StaticBody3D
var rig: CharRig
var modify_cb := Callable()   # extra pose work after the head turns (the Officer's arms)
var eye_target = null
var attachments := []        # {node, bone, off, bone2, f}
var body_mat: StandardMaterial3D
var goal = null              # where a follower is walking to
var run := false
var walk_speed := 1.0
var _dt := 1.0 / 60.0
var mh: MeshInstance3D        # the MetaHuman head, when this character wears one
var _eye_yaw := 0.0
var _eye_pitch := 0.0
var mh_eyes := {}             # eye-look shape indices
var visual_active := true

## Keep nearby motion at full rate; stop posing characters too far away to read.
## (How far is too far: at 32 m, as it was, a man is still a twentieth of the picture's height. He stood frozen as you
## came down the path and jumped into his pose as you crossed the line. The showcase video has no limit at all.)
static var visual_range := 55.0
func update_visual_distance(camera_position: Vector3) -> void:
	var threshold := visual_range + (6.0 if visual_active else 0.0)
	var active_now := global_position.distance_squared_to(camera_position) < threshold * threshold
	if active_now == visual_active: return
	visual_active = active_now
	if anim: anim.active = active_now
	if rig: rig.active = active_now
	if active_now and anim: anim.advance(0.0)

static var debug_nomh := OS.get_cmdline_user_args().has("--nomh")
static var debug_nogarment := OS.get_cmdline_user_args().has("--nogarment")
static var debug_nobody := OS.get_cmdline_user_args().has("--nobody")

static func load_library() -> void:
	if LIB: return
	LIB = AnimationLibrary.new()
	var ref: Skeleton3D = null
	var ref_scene: Node = load("res://assets/chars/officer.fbx").instantiate()
	ref = ref_scene.get_node("Skeleton3D")
	for k in ANIMS:
		var res = load("res://assets/%s.fbx" % ANIMS[k])
		if res == null:
			push_warning("missing animation " + ANIMS[k]); continue
		var sc: Node = res.instantiate()
		var ap: AnimationPlayer = sc.get_node("AnimationPlayer")
		var src: Animation = ap.get_animation(ap.get_animation_list()[0])
		var a: Animation = src.duplicate(true)
		for t in range(a.get_track_count() - 1, -1, -1):
			var path := str(a.track_get_path(t))
			var ok := path.begins_with("Skeleton3D:Bip01") and not path.contains("Footsteps") and a.track_get_type(t) != Animation.TYPE_SCALE_3D
			if ok:
				var bn := path.substr(path.find(":") + 1)
				if ref.find_bone(bn) < 0: ok = false
			if not ok: a.remove_track(t)
		if k in LOCO or k in ["walk_start", "walk_stop"]:
			# on the spot: the game moves the character, so the root gives up the travel the game will give him (an even
			# pace; setting off and stopping, the pace kept in CLIP_PROFILE) and keeps the rest, which is the hips' own
			# surge and sway within each step, a few centimetres. (The root used to be pinned where it started. The feet
			# then took up that surge instead: a foot on the ground crept back and forth under him.)
			var pt := a.find_track(NodePath("Skeleton3D:Bip01"), Animation.TYPE_POSITION_3D)
			if pt >= 0 and a.track_get_key_count(pt) > 0:
				var v0: Vector3 = a.track_get_key_value(pt, 0)
				var vn: Vector3 = a.track_get_key_value(pt, a.track_get_key_count(pt) - 1)
				var dist := Vector2(vn.x - v0.x, vn.z - v0.z).length() * SCALE
				var way := Vector3(vn.x - v0.x, 0, vn.z - v0.z).normalized()
				var t0 := a.track_get_key_time(pt, 0); var tn := a.track_get_key_time(pt, a.track_get_key_count(pt) - 1)
				if k in LOCO:
					if dist > 0.2: CLIP_MPS[k] = dist / a.length
					if k == "walk" and dist > 0.2: WALK_MPS = dist / a.length
				else:
					# setting off and stopping are not at an even pace: keep how fast the clip goes at each moment
					var prof := PackedFloat32Array()
					for i in 17:
						var ta := a.length * maxf(i - 0.5, 0.0) / 16.0; var tb := a.length * minf(i + 0.5, 16.0) / 16.0
						var pa: Vector3 = a.position_track_interpolate(pt, ta); var pb: Vector3 = a.position_track_interpolate(pt, tb)
						prof.append(Vector2(pb.x - pa.x, pb.z - pa.z).length() * SCALE / maxf(tb - ta, 1e-4))
					CLIP_PROFILE[k] = prof; CLIP_TRAVEL[k] = dist
				for i in a.track_get_key_count(pt):
					var v: Vector3 = a.track_get_key_value(pt, i)
					var tk := a.track_get_key_time(pt, i)
					# metres the game has moved him by this moment of the clip
					var gone := dist * (tk - t0) / maxf(tn - t0, 1e-5)
					if CLIP_PROFILE.has(k):
						var pr: PackedFloat32Array = CLIP_PROFILE[k]
						var f := clampf(tk / a.length, 0.0, 1.0) * 16.0; var whole := mini(int(f), 15)
						gone = 0.0
						for j in whole: gone += (pr[j] + pr[j + 1]) * 0.5 * a.length / 16.0
						gone += (pr[whole] + lerpf(pr[whole], pr[whole + 1], f - whole)) * 0.5 * (f - whole) * a.length / 16.0
					a.track_set_key_value(pt, i, v - way * (gone / SCALE))
		elif k in ["turn_l", "turn_r"]:
			# a turn on the spot: the game turns the character, so the root's own turning is taken out of the clip
			# (the feet then step round under a body that keeps facing forward), and how far round it has got is kept
			var rt := a.find_track(NodePath("Skeleton3D:Bip01"), Animation.TYPE_ROTATION_3D)
			var pt3 := a.find_track(NodePath("Skeleton3D:Bip01"), Animation.TYPE_POSITION_3D)
			if rt >= 0 and a.track_get_key_count(rt) > 1:
				var q0: Quaternion = a.track_get_key_value(rt, 0)
				var yaw_at := func(t: float) -> float:
					var h: Vector3 = (a.rotation_track_interpolate(rt, t) * q0.inverse()) * Vector3(0, 0, 1)
					return atan2(h.x, h.z)
				var total: float = yaw_at.call(a.length)
				var curve := PackedFloat32Array()
				for i in 33: curve.append(clampf(float(yaw_at.call(a.length * i / 32.0)) / (total if absf(total) > 0.01 else 1.0), 0.0, 1.0))
				CLIP_YAW[k] = curve
				if pt3 >= 0:
					var p0: Vector3 = a.track_get_key_value(pt3, 0)
					var fixed := []
					for i in a.track_get_key_count(pt3):
						var p: Vector3 = a.track_get_key_value(pt3, i)
						var un := Quaternion(Vector3.UP, -float(yaw_at.call(a.track_get_key_time(pt3, i))))
						var pr := un * Vector3(p.x - p0.x, 0, p.z - p0.z)
						fixed.append(Vector3(p0.x + pr.x, p.y, p0.z + pr.z))
					for i in fixed.size(): a.track_set_key_value(pt3, i, fixed[i])
				var fixed_q := []
				for i in a.track_get_key_count(rt):
					fixed_q.append(Quaternion(Vector3.UP, -float(yaw_at.call(a.track_get_key_time(rt, i)))) * (a.track_get_key_value(rt, i) as Quaternion))
				for i in fixed_q.size(): a.track_set_key_value(rt, i, fixed_q[i])
		else:
			# make every loop close: spread any drift of the root over the clip so the last frame meets the first
			var pt2 := a.find_track(NodePath("Skeleton3D:Bip01"), Animation.TYPE_POSITION_3D)
			var nk := a.track_get_key_count(pt2) if pt2 >= 0 else 0
			if nk > 1:
				var v0: Vector3 = a.track_get_key_value(pt2, 0)
				var v1: Vector3 = a.track_get_key_value(pt2, nk - 1)
				var drift := Vector3(v1.x - v0.x, 0, v1.z - v0.z)
				for i in nk:
					var v: Vector3 = a.track_get_key_value(pt2, i)
					a.track_set_key_value(pt2, i, v - drift * (a.track_get_key_time(pt2, i) / maxf(a.length, 0.001)))
		a.loop_mode = Animation.LOOP_NONE if k in ONE_SHOT else Animation.LOOP_LINEAR
		LIB.add_animation(k, a)
		sc.free()
	ref_scene.free()

static func tex(name: String) -> Texture2D:
	return load("res://assets/chars/%s.jpg" % name)

func setup(k: String) -> void:
	key = k
	name = k.capitalize()
	rotation_order = EULER_ORDER_YXZ
	var f: Dictionary = FILES[k]
	model = load("res://assets/chars/%s.fbx" % f.fbx).instantiate()
	model.scale = Vector3.ONE * SCALE
	add_child(model)
	skel = model.get_node("Skeleton3D")
	anim = model.get_node("AnimationPlayer")
	for i in skel.get_bone_count(): bones[skel.get_bone_name(i)] = i
	_legs_setup()
	var use_mh := not debug_nomh and MHHead.has(k)
	garment_planned = use_mh and not debug_nogarment and ResourceLoader.exists("res://assets/garments/%s.res" % k)
	var smooth := "res://assets/chars/%s_body_smooth.res" % k
	for c in skel.get_children():
		if c is MeshInstance3D:
			# under a MetaHuman head, the body is the subdivided one (tools/rb_smooth.gd), without the old head
			if use_mh and ResourceLoader.exists(smooth): c.mesh = load(smooth)
			# with a fitted garment (tools/garment_fit.gd), the body loses the triangles the garment covers
			var fit := "res://assets/chars/%s_body_fit.res" % k
			if use_mh and not debug_nogarment and ResourceLoader.exists(fit): c.mesh = load(fit)
			# bystanders render on layer 6 too, so the repair panels' cameras can leave them out
			if k != "condemned": c.layers = 1 << 5
			meshes.append(c)
			_dress(c, f)
			if c.mesh.get_blend_shape_count() > 0: face_mesh = c
	if use_mh: _metahuman()
	if use_mh and not debug_nogarment and ResourceLoader.exists("res://assets/garments/%s.res" % k): _garment()
	if face_mesh:
		var names := {}
		for i in face_mesh.mesh.get_blend_shape_count():
			var bn := str(face_mesh.mesh.get_blend_shape_name(i))
			names[bn.substr(bn.find(".") + 1)] = i
		for fk in FACE:
			var arr := []
			for n in FACE[fk]:
				if names.has(n): arr.append(names[n])
			blend[fk] = arr
	for lib in anim.get_animation_library_list(): anim.remove_animation_library(lib)
	anim.add_animation_library("", LIB)
	anim.playback_default_blend_time = 0.4
	rig = CharRig.new()
	rig.ch = self
	skel.add_child(rig)
	proxy = StaticBody3D.new()
	proxy.collision_layer = 2; proxy.collision_mask = 0
	proxy.set_meta("key", k)
	var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.32; cap.height = 1.8
	cs.shape = cap; cs.position.y = 0.9
	proxy.add_child(cs)
	add_child(proxy)
	blink_t = 1.0 + randf() * 3.0

## A scanned or sculpted garment fitted to this skeleton (tools/garment_fit.gd): skinned with the bind poses it was
## fitted in, so it follows every animation the body plays.
var garment: MeshInstance3D
var garment_planned := false
func _garment() -> void:
	var m: ArrayMesh = load("res://assets/garments/%s.res" % key)
	var sk := Skin.new()
	var names: Array = m.get_meta("bind_names"); var poses: Array = m.get_meta("bind_poses")
	for i in names.size(): sk.add_named_bind(names[i], poses[i])
	garment = MeshInstance3D.new(); garment.mesh = m; garment.skin = sk
	if key != "condemned": garment.layers = 1 << 5
	garment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	garment.extra_cull_margin = 2.0
	garment.lod_bias = 4.0   # layered clothing: coarse levels let an inner layer show through, so keep detail longer
	for surface in m.get_surface_count():
		var surface_name := m.surface_get_name(surface).to_lower()
		var source := m.surface_get_material(surface)
		if source is StandardMaterial3D and (surface_name.contains("coat") or surface_name.contains("trousers")):
			var cloth := cloth_material(source)
			if key == "soldier" and surface_name.contains("trousers"):
				# Leave clearance beneath the tunic without moving its belt or buttons.
				cloth.grow = true; cloth.grow_amount = -0.008
			garment.set_surface_override_material(surface, _hang_material(cloth) if surface_name.contains("coat") and m.has_meta("hang") else cloth)
		elif source is BaseMaterial3D and m.get_surface_count() == 1 and m.has_meta("hang"):
			# (The scanned shirt came lit from within: its picture of itself, glowing at three quarters strength on top of
			# the light that fell on it. It stood in the valley like a paper cut-out, flat white in sun and shade alike.
			# It is cloth: it takes the light and the shadow there is.)
			var linen: BaseMaterial3D = source.duplicate()
			linen.emission_enabled = false; linen.roughness = 0.9
			garment.set_surface_override_material(surface, _hang_material(linen))
		elif source is StandardMaterial3D and surface_name.contains("belt"):
			# the belt lies in the same surface as the tunic under it, and the cloth came through it in patches (the belt
			# looked broken across his back): drawn a few millimetres proud, it is whole
			var leather: StandardMaterial3D = source.duplicate()
			leather.grow = true; leather.grow_amount = 0.006
			garment.set_surface_override_material(surface, leather)
	skel.add_child(garment)
	garment.skeleton = NodePath("..")
	meshes.append(garment)
	if debug_nobody:
		for c in skel.get_children():
			if c is MeshInstance3D and c != garment and c != mh: c.visible = false

# ---------- cloth that hangs free ----------
# A fitted garment is skinned to the bones and nothing else, so a tunic's skirt moved as one piece with the hips: he
# set off, turned and stopped inside a tin skirt. tools/garment_hang.gd marks the cloth that hangs free (in the
# vertex colours' red: 0 at the waist, 1 at the hem); here that cloth is moved, in the material's vertex shader, by
# what a weight hung from his hips on a short cord would do: it trails when he sets off, swings on when he stops,
# sways with each step, comes round late when he turns, and stirs a little in the wind.
const HANG_UNIFORMS := """
uniform vec3 hang_lag = vec3(0.0);
uniform float hang_twist = 0.0;
uniform vec3 hang_pivot = vec3(0.0, 1.0, 0.0);
uniform float hang_wind = 0.0;
uniform float hang_time = 0.0;
uniform vec3 hang_lu = vec3(0.0);
uniform vec3 hang_lf = vec3(0.0);
uniform vec3 hang_ru = vec3(0.0);
uniform vec3 hang_rf = vec3(0.0);
"""
const HANG_VERTEX := """
	{
		float hang_w = COLOR.r * COLOR.r;
		if (hang_w > 0.0001) {
			vec3 hang_r = VERTEX - hang_pivot;
			float hang_a = hang_twist * hang_w;
			float hang_c = cos(hang_a); float hang_s = sin(hang_a);
			hang_r.xz = vec2(hang_r.x * hang_c + hang_r.z * hang_s, hang_r.z * hang_c - hang_r.x * hang_s);
			VERTEX = hang_pivot + hang_r + hang_lag * hang_w;
			VERTEX += NORMAL * (sin(hang_time * 2.1 + VERTEX.y * 11.0 + VERTEX.x * 7.0) + 0.6 * sin(hang_time * 3.4 + VERTEX.z * 13.0)) * 0.003 * hang_w * hang_wind;
		}
		// the sleeves (green: the left one, blue: the right; alpha: how much of it is the forearm's)
		VERTEX += mix(hang_lu, hang_lf, COLOR.a) * COLOR.g + mix(hang_ru, hang_rf, COLOR.a) * COLOR.b;
	}
"""
var _hang_mats: Array = []

## the same material, as a shader that also moves the marked cloth
func _hang_material(src: BaseMaterial3D) -> Material:
	var sm := Mats.moved(src, HANG_UNIFORMS, HANG_VERTEX)
	if sm is ShaderMaterial:
		(sm as ShaderMaterial).set_shader_parameter("hang_wind", 0.7)
		_hang_mats.append(sm)
	return sm

var _hang_q := Vector3.ZERO           # the weight hung from his hips: where it is, how fast it goes
var _hang_qv := Vector3.ZERO
var _hang_phi := 0.0                  # ... and the way it faces
var _hang_phiv := 0.0
var _hang_last := Vector3(1e9, 0, 0)
var _hang_yaw := 0.0
var _hang_t := randf() * 20.0
var _sleeve := {}                     # each half of each sleeve: a weight that follows its arm, a little late
static var _sleeve_sag := float(OS.get_environment("SLEEVE_SAG")) if OS.has_environment("SLEEVE_SAG") else 1.0     # (a test can exaggerate it)
func _hang(dt: float) -> void:
	if _hang_mats.is_empty() or garment == null or not garment.visible or dt <= 0.0: return
	var hips := bone_world("Bip01 Pelvis")
	var yaw := rotation.y
	# set down somewhere new, or lying down: it hangs still
	if hips.distance_to(_hang_last) > 0.5 or absf(wrapf(yaw - _hang_yaw, -PI, PI)) > 1.2 or lying:
		_hang_q = hips; _hang_qv = Vector3.ZERO; _hang_phi = yaw; _hang_phiv = 0.0
		_hang_last = hips; _hang_yaw = yaw
	var v := (hips - _hang_last) / dt
	var yv := wrapf(yaw - _hang_yaw, -PI, PI) / dt
	_hang_last = hips; _hang_yaw = yaw
	# (about one and a half swings a second, dying away in two or three; the air holds it back a little, so it trails
	# a couple of centimetres at a walk)
	var n := maxi(1, int(ceil(dt / 0.012))); var h := dt / n
	for i in n:
		var acc := (hips - _hang_q) * 88.0 - (_hang_qv - v) * 5.3 - _hang_qv * 1.6
		acc.y = 0.0
		_hang_qv += acc * h; _hang_q += _hang_qv * h
		_hang_phiv += (wrapf(yaw - _hang_phi, -PI, PI) * 57.0 - (_hang_phiv - yv) * 4.5 - _hang_phiv * 1.0) * h
		_hang_phi += _hang_phiv * h
	var lag := _hang_q - hips; lag.y = 0.0
	if lag.length() > 0.07:
		lag = lag.limit_length(0.07); _hang_q = hips + lag
	_hang_q.y = hips.y
	var twist := wrapf(_hang_phi - yaw, -PI, PI)
	if absf(twist) > 0.3:
		twist = clampf(twist, -0.3, 0.3); _hang_phi = yaw + twist
	_hang_t += dt
	var lag_here := skel.global_basis.inverse() * lag
	var pivot := skel.global_transform.affine_inverse() * hips
	# The sleeves. A sleeve is a tube skinned to the arm: with the arm held out it stood round it like a pipe. Cloth
	# rests on top of an arm and hangs under it, so each half of each sleeve is let down by how far its arm is from
	# hanging straight (nothing when it hangs, two centimetres held level), and it trails the arm a little as it moves.
	var arms := {}
	for sd in ["L", "R"]:
		var joints := [bone_world("Bip01 %s UpperArm" % sd), bone_world("Bip01 %s Forearm" % sd), bone_world("Bip01 %s Hand" % sd)]
		for part in 2:
			var along: Vector3 = ((joints[part + 1] as Vector3) - (joints[part] as Vector3)).normalized()
			var sag: Vector3 = (Vector3.DOWN - along * Vector3.DOWN.dot(along)) * ((0.018 if part == 0 else 0.022) * _sleeve_sag)
			var mid: Vector3 = (joints[part] as Vector3).lerp(joints[part + 1], 0.6)
			var id: String = sd + str(part)
			if not _sleeve.has(id) or (_sleeve[id].p as Vector3).distance_to(mid) > 0.4 or lying: _sleeve[id] = {"p": mid, "v": Vector3.ZERO}
			var st: Dictionary = _sleeve[id]
			for i in n:
				st.v += ((mid - st.p) * 140.0 - st.v * 13.0) * h
				st.p += st.v * h
			arms[id] = skel.global_basis.inverse() * (sag + ((st.p as Vector3) - mid).limit_length(0.025))
	for sm in _hang_mats:
		sm.set_shader_parameter("hang_lag", lag_here); sm.set_shader_parameter("hang_twist", twist)
		sm.set_shader_parameter("hang_pivot", pivot); sm.set_shader_parameter("hang_time", _hang_t)
		sm.set_shader_parameter("hang_lu", arms.L0); sm.set_shader_parameter("hang_lf", arms.L1)
		sm.set_shader_parameter("hang_ru", arms.R0); sm.set_shader_parameter("hang_rf", arms.R1)

## Keep the fitted uniform's dye and sculpted folds, with quiet variations in the wool.
## The bake removes its historical insignia texture; a flat replacement also erased the fabric.
static var _cloth_grain: NoiseTexture2D
static var _cloth_roughness: NoiseTexture2D
static func cloth_material(source: StandardMaterial3D) -> StandardMaterial3D:
	if not _cloth_grain:
		_cloth_grain = Mats.noise(1821, 0.34, 3, 512).duplicate()
		var grain_range := Gradient.new()
		grain_range.set_color(0, Color(0.88, 0.88, 0.88))
		grain_range.set_color(1, Color(1.0, 1.0, 1.0))
		_cloth_grain.color_ramp = grain_range
		_cloth_roughness = Mats.noise(1822, 0.09, 3, 256).duplicate()
		var roughness_range := Gradient.new()
		roughness_range.set_color(0, Color(0.88, 0.88, 0.88))
		roughness_range.set_color(1, Color(1.0, 1.0, 1.0))
		_cloth_roughness.color_ramp = roughness_range
	var cloth: StandardMaterial3D = source.duplicate()
	cloth.albedo_texture = _cloth_grain
	cloth.roughness = 0.94
	cloth.roughness_texture = _cloth_roughness
	cloth.metallic_specular = 0.2
	cloth.rim_enabled = true; cloth.rim = 0.12; cloth.rim_tint = 0.6
	return cloth

## taking the garment off (the Officer folds his jacket): hide it and give the body back its covered parts
func remove_garment() -> void:
	if not garment: return
	# The whole fitted garment goes, trousers and belt too: where the tunic's skirt lay over them the fitted trousers
	# have no cloth at all (hidden layers are cut away when a garment is fitted), so with only the tunic hidden his
	# own legs showed through them in patches. The body under it wears the same uniform trousers, a belt and his shirt
	# (assets/chars/officer_shirt.jpg, tools/shirt_tex.gd), all in one piece.
	garment.visible = false
	var smooth := "res://assets/chars/%s_body_smooth.res" % key
	# the body was loaded trimmed (its covered parts dropped) and then copied with a second UV set, so it has no
	# resource path to recognise it by: swap every body mesh of this character for the full smoothed one
	if not ResourceLoader.exists(smooth): return
	for c in skel.get_children():
		if c is MeshInstance3D and c != garment and c != mh:
			var keep := []
			for s in c.mesh.get_surface_count(): keep.append(c.get_surface_override_material(s))
			c.mesh = _with_uv2(load(smooth))
			for s in mini(keep.size(), c.mesh.get_surface_count()): c.set_surface_override_material(s, keep[s])

## Replace the Rocketbox head with the MetaHuman one: same eyes, same neck, skinned to the body's spine, neck and head.
## The base of the neck. The MetaHuman head ends in a ragged edge at the collar bones, and the body it sits on is
## loaded without the Rocketbox head's surface, which carried the hollow of the throat and the chest in an open collar
## as well as the head: so every open collar had holes in it, and the room showed through. That part of the old
## surface (what the neck's and the chest's bones mostly carry) is fetched from the character's own file
## and shown again, in the colour of the new head's skin.
func _neck_base() -> void:
	var scene: Node = load("res://assets/chars/%s.fbx" % FILES[key].fbx).instantiate()
	var sk2: Skeleton3D = scene.get_node_or_null("Skeleton3D")
	var src: MeshInstance3D = null
	if sk2:
		for c in sk2.get_children():
			if c is MeshInstance3D: src = c
	if src == null or src.skin == null:
		scene.free(); return
	# (the colour of the new neck where it ends: the two meet there. A fitted shirt's collar is put round both of them
	# by tools/garment_tailor.gd, so this skin does not come out through the cloth.)
	var tone := _neck_tone(_body_skin(src, sk2))
	for s in src.mesh.get_surface_count():
		var nm := (src.mesh.surface_get_material(s).resource_name if src.mesh.surface_get_material(s) else "").to_lower()
		if not nm.contains("head"): continue
		var arr := src.mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_BONES] == null or arr[Mesh.ARRAY_INDEX] == null: continue
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if n == 0: continue
		var per := bo.size() / n
		var of_head := PackedByteArray()
		for i in src.skin.get_bind_count():
			var bn := str(src.skin.get_bind_name(i))
			if bn == "": bn = sk2.get_bone_name(src.skin.get_bind_bone(i))
			of_head.append(0 if (bn.contains("Neck") or bn.contains("Spine") or bn.contains("Clavicle") or bn.contains("Pelvis") or bn == "Bip01") else 1)
		var on_head := PackedFloat32Array(); on_head.resize(n)
		for v in n:
			for k in per:
				if of_head[bo[v * per + k]] == 1: on_head[v] += we[v * per + k]
		var keep := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			# (up to where the head's own bones carry two thirds: high enough to go behind the new neck's ragged edge)
			if on_head[ix[t]] < 0.65 and on_head[ix[t + 1]] < 0.65 and on_head[ix[t + 2]] < 0.65:
				keep.append(ix[t]); keep.append(ix[t + 1]); keep.append(ix[t + 2])
		if keep.size() < 9: continue
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		var skin_m := _skin_like(tone)
		var mi := MeshInstance3D.new(); mi.mesh = am; mi.material_override = skin_m; mi.skin = src.skin
		mi.layers = mh.layers if mh else 1; mi.extra_cull_margin = 2.0
		skel.add_child(mi); mi.skeleton = NodePath("..")
		mi.transform = src.transform
	scene.free()
	# and inside the throat, a plug of the same colour: where the two necks still do not quite meet under the chin
	# (the first townsman's), what shows through the slit is skin and not the sky
	var ni: int = bones.get("Bip01 Neck", -1)
	if ni >= 0:
		var hold := BoneAttachment3D.new(); skel.add_child(hold); hold.bone_name = "Bip01 Neck"
		var plug := MeshInstance3D.new(); var ball := SphereMesh.new(); ball.radius = 0.044; ball.height = 0.1; ball.radial_segments = 16; ball.rings = 8
		plug.mesh = ball
		plug.material_override = _skin_like(tone.darkened(0.08)); plug.layers = mh.layers if mh else 1
		plug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hold.add_child(plug)
		var rest := skel.get_bone_global_rest(ni)
		plug.transform = rest.affine_inverse() * Transform3D(Basis(), rest.origin + Vector3(0, 0.06, 0.012))

## The colour of the new head's skin along its lower edge, at the base of the neck, from its own picture: the old
## neck's base begins there, and a different tone made a line across his throat.
static var _neck_tones := {}
func _neck_tone(otherwise: Color) -> Color:
	if _neck_tones.has(key): return _neck_tones[key]
	var tone := otherwise
	var m: Material = mh.get_active_material(0) if mh != null else null
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null:
		var img := (m as BaseMaterial3D).albedo_texture.get_image()
		var arr := mh.mesh.surface_get_arrays(0)
		if img != null and arr[Mesh.ARRAY_TEX_UV] != null:
			if img.is_compressed(): img.decompress()
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var low := 1e9                                   # (the head's mesh stands with z up)
			for v in vs: low = minf(low, v.z)
			var sum := Vector3.ZERO; var n := 0
			for i in vs.size():
				if vs[i].z > low + 0.05: continue
				var c := img.get_pixel(clampi(int(fposmod(uv[i].x, 1.0) * img.get_width()), 0, img.get_width() - 1), clampi(int(fposmod(uv[i].y, 1.0) * img.get_height()), 0, img.get_height() - 1))
				sum += Vector3(c.r, c.g, c.b); n += 1
			if n > 20:
				var t := (m as BaseMaterial3D).albedo_color
				tone = Color(sum.x / n * t.r, sum.y / n * t.g, sum.z / n * t.b)
	_neck_tones[key] = tone
	return tone

## a material lit the way his arms and hands are, in one colour
func _skin_like(tone: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = body_mat.duplicate() if body_mat != null else StandardMaterial3D.new()
	m.albedo_texture = null; m.albedo_color = tone
	m.normal_enabled = false; m.detail_enabled = false
	return m

## The colour of his skin where it shows: his hands, as the body's own picture has them (they were matched to the new
## head). A man in gloves has no such skin; then it is the middle of what is skin in the head's own picture.
func _body_skin(src: MeshInstance3D, sk2: Skeleton3D) -> Color:
	if body_mat == null or body_mat.albedo_texture == null: return _skin_tone()
	var img := body_mat.albedo_texture.get_image()
	if img == null: return _skin_tone()
	if img.is_compressed(): img.decompress()
	var sum := Vector3.ZERO; var n := 0
	for s in src.mesh.get_surface_count():
		var nm := (src.mesh.surface_get_material(s).resource_name if src.mesh.surface_get_material(s) else "").to_lower()
		if not nm.contains("body"): continue
		var arr := src.mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_BONES] == null or arr[Mesh.ARRAY_TEX_UV] == null: continue
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var per := bo.size() / uv.size()
		for v in range(0, uv.size(), 3):
			var on_hand := 0.0
			for k in per:
				var bn := str(src.skin.get_bind_name(bo[v * per + k]))
				if bn == "": bn = sk2.get_bone_name(src.skin.get_bind_bone(bo[v * per + k]))
				if bn.ends_with(" Hand"): on_hand += we[v * per + k]
			if on_hand < 0.9: continue
			var c := img.get_pixel(clampi(int(uv[v].x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv[v].y * img.get_height()), 0, img.get_height() - 1))
			if c.get_luminance() > 0.12 and c.s > 0.15 and c.r > c.b:
				sum += Vector3(c.r, c.g, c.b); n += 1
	if n < 6: return _skin_tone()
	var t := body_mat.albedo_color
	return Color(sum.x / n * t.r, sum.y / n * t.g, sum.z / n * t.b)

## the colour of the new head's skin: the middle of what is skin in its own picture
func _skin_tone() -> Color:
	var tone := Color(0.62, 0.45, 0.36)
	var m: Material = mh.get_active_material(0) if mh != null else null
	var tex: Texture2D = null; var tint := Color.WHITE
	if m is BaseMaterial3D:
		tex = (m as BaseMaterial3D).albedo_texture; tint = (m as BaseMaterial3D).albedo_color
	elif m is ShaderMaterial:
		for pn in ["texture_albedo", "albedo_texture", "albedo_tex", "tex_albedo"]:
			var v = (m as ShaderMaterial).get_shader_parameter(pn)
			if v is Texture2D: tex = v; break
	if tex == null: return tone
	var img := tex.get_image()
	if img == null: return tone
	if img.is_compressed(): img.decompress()
	var found := []
	for y in range(img.get_height() / 16, img.get_height(), img.get_height() / 16):
		for x in range(img.get_width() / 16, img.get_width(), img.get_width() / 16):
			var c := img.get_pixel(x, y)
			if c.get_luminance() > 0.12 and c.get_luminance() < 0.9 and c.s > 0.1 and c.r > c.b: found.append(c)
	if found.size() < 8: return tone
	found.sort_custom(func(p, q): return p.get_luminance() < q.get_luminance())
	var mid: Color = found[found.size() / 2]
	return Color(mid.r * tint.r, mid.g * tint.g, mid.b * tint.b)

func _metahuman() -> void:
	# hide the Rocketbox head, its hair and any cap
	for src in meshes:
		for s in src.mesh.get_surface_count():
			var nm := (src.mesh.surface_get_material(s).resource_name if src.mesh.surface_get_material(s) else "").to_lower()
			if nm.contains("head") or nm.contains("opacity") or nm.contains("hair") or nm.contains("helmet"):
				var inv := StandardMaterial3D.new(); inv.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; inv.albedo_color = Color(0, 0, 0, 0)
				src.set_surface_override_material(s, inv)
	mh = MHHead.instance(key)
	if key != "condemned": mh.layers = 1 << 5
	mh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mh.extra_cull_margin = 2.0
	var keep: Array = mh.mesh.get_meta("keep_bones")
	var rest: Dictionary = mh.mesh.get_meta("keep_rest")
	# the face mesh is Z-up; turn it Y-up, scale to the Rocketbox eye spacing and sit its eyes on his
	var rot := Basis(Vector3.RIGHT, -PI / 2)
	var me_l: Vector3 = rot * (rest["FACIAL_L_Eye"] as Transform3D).origin
	var me_r: Vector3 = rot * (rest["FACIAL_R_Eye"] as Transform3D).origin
	var re_l := skel.get_bone_global_rest(bones["Bip01 LEye"]).origin
	var re_r := skel.get_bone_global_rest(bones["Bip01 REye"]).origin
	# real proportions: the Rocketbox heads are stylised with wide-set eyes, so matching their eye spacing made every
	# MetaHuman head ~5% too big for its body. Keep the MetaHuman at its own size; only its position follows the eyes.
	var sc := 1.0
	var a := Transform3D(rot.scaled(Vector3.ONE * sc), Vector3.ZERO)
	a.origin = (re_l + re_r) * 0.5 - (me_l + me_r) * 0.5 * sc
	var lname := "Bip01 L Clavicle" if (signf(me_l.x) == signf(re_l.x)) else "Bip01 R Clavicle"
	var rname := "Bip01 R Clavicle" if lname == "Bip01 L Clavicle" else "Bip01 L Clavicle"
	var to_rb := {"spine_04": "Bip01 Spine2", "spine_05": "Bip01 Spine2", "clavicle_l": lname, "clavicle_r": rname,
		"neck_01": "Bip01 Neck", "neck_02": "Bip01 Neck", "head": "Bip01 Head"}
	var sk := Skin.new()
	for kb in keep:
		var bi: int = bones[to_rb[kb]]
		sk.add_named_bind(to_rb[kb], skel.get_bone_global_rest(bi).affine_inverse() * a)
	mh.skin = sk
	skel.add_child(mh)
	mh.skeleton = NodePath("..")
	# Scalp hair follows the same head/neck skin without duplicating facial-expression buffers.
	for part in mh.get_children():
		if part is MeshInstance3D:
			part.skin = sk
			part.skeleton = NodePath("../..")
			part.layers = mh.layers
			part.extra_cull_margin = mh.extra_cull_margin
			part.cast_shadow = mh.cast_shadow
	face_mesh = mh
	for n in ["EyeLookUpLeft", "EyeLookUpRight", "EyeLookDownLeft", "EyeLookDownRight", "EyeLookInLeft", "EyeLookInRight", "EyeLookOutLeft", "EyeLookOutRight"]:
		for i in mh.mesh.get_blend_shape_count():
			if str(mh.mesh.get_blend_shape_name(i)).ends_with(n): mh_eyes[n] = i
	if not garment_planned or key == "condemned": _neck_base()        # (his shirt's collar is open too; the uniforms' are not)
	print("metahuman head on ", key, " scale ", sc)

## copy of a mesh with UV2 = UV1 (for the cloth weave detail); blend shapes and skin weights are kept
static var _uv2_cache := {}
static func _with_uv2(m: ArrayMesh) -> ArrayMesh:
	if _uv2_cache.has(m): return _uv2_cache[m]
	var out := ArrayMesh.new()
	out.blend_shape_mode = m.blend_shape_mode
	for b in m.get_blend_shape_count(): out.add_blend_shape(m.get_blend_shape_name(b))
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		arr[Mesh.ARRAY_TEX_UV2] = arr[Mesh.ARRAY_TEX_UV]
		var bs := m.surface_get_blend_shape_arrays(s)
		for b in bs: b[Mesh.ARRAY_TEX_UV2] = null
		out.add_surface_from_arrays(m.surface_get_primitive_type(s), arr, bs, {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, m.surface_get_material(s))
		out.surface_set_name(s, m.surface_get_name(s))
	_uv2_cache[m] = out
	return out

func _dress(mi: MeshInstance3D, f: Dictionary) -> void:
	mi.mesh = _with_uv2(mi.mesh)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.extra_cull_margin = 2.0
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s)
		var nm := (src.resource_name if src else "").to_lower()
		var m: Material
		if nm.contains("helmet"):
			var inv := StandardMaterial3D.new(); inv.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; inv.albedo_color = Color(0, 0, 0, 0)
			m = inv
		elif nm.contains("opacity"):
			var h := StandardMaterial3D.new()
			h.albedo_texture = load("res://assets/chars/%s.png" % f.hair)
			h.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
			h.alpha_hash_scale = 1.0
			h.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
			h.cull_mode = BaseMaterial3D.CULL_DISABLED
			h.roughness = 0.75
			h.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			h.anisotropy_enabled = true; h.anisotropy = 0.6
			m = h
		else:
			var part := "head" if nm.contains("head") else "body"
			var sm := StandardMaterial3D.new()
			sm.albedo_texture = tex(f[part])
			# a fitted garment may come with a body texture repainted where skin now shows (short sleeves)
			var fit_tex := "res://assets/chars/%s_body_fit.jpg" % key
			if part == "body" and garment_planned and ResourceLoader.exists(fit_tex): sm.albedo_texture = load(fit_tex)
			sm.normal_enabled = true
			sm.normal_texture = tex(f[part] + "_n")
			# ... and with the body's relief laid flat there (bare skin is not knitted)
			var fit_n := "res://assets/chars/%s_body_fit_n.jpg" % key
			if part == "body" and garment_planned and ResourceLoader.exists(fit_n): sm.normal_texture = load(fit_n)
			sm.normal_scale = 1.0 if part == "head" else 0.85
			sm.roughness = 0.5 if part == "head" else 0.86
			sm.metallic = 0.0
			sm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			if part == "head":
				# pores and fine creases under the painted texture, and a little oil on the skin
				sm.detail_enabled = true
				sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				sm.detail_albedo = Mats.noise(801, 0.6, 2, 256)
				sm.detail_normal = Mats.noise(802, 0.9, 3, 512, true, 2.5)
				sm.detail_mask = null
				sm.uv1_scale = Vector3.ONE
				sm.uv2_scale = Vector3(14, 14, 14)
				sm.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
				sm.roughness_texture = Mats.noise(803, 0.08, 4, 256)
				sm.roughness = 0.95
				sm.clearcoat_enabled = true; sm.clearcoat = 0.12; sm.clearcoat_roughness = 0.35
				sm.subsurf_scatter_enabled = true
				sm.subsurf_scatter_strength = 0.12
				sm.subsurf_scatter_skin_mode = true
				sm.rim_enabled = true; sm.rim = 0.12; sm.rim_tint = 0.6
			elif garment_planned:
				# This trimmed mesh now contains the hands, neck and boots. Cloth weave and a strong
				# fabric rim on exposed skin made the hands look luminous beside the realistic face.
				sm.roughness = 0.68
				sm.metallic_specular = 0.3
				sm.subsurf_scatter_enabled = true
				sm.subsurf_scatter_strength = 0.12
				sm.subsurf_scatter_skin_mode = true
				sm.rim_enabled = false
				sm.detail_enabled = false
				body_mat = sm
			else:
				# cloth catches light along its edges (fabric sheen); the faces and hands on this texture keep a little scatter
				sm.subsurf_scatter_enabled = true
				sm.subsurf_scatter_strength = 0.06
				sm.subsurf_scatter_skin_mode = true
				sm.rim_enabled = true; sm.rim = 0.35; sm.rim_tint = 0.7
				sm.roughness = 0.9
				# woven threads up close (UV2 is a copy of UV1, tiled)
				sm.detail_enabled = true
				sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				sm.detail_albedo = null
				sm.detail_normal = Mats.weave_normal()
				sm.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
				sm.uv2_scale = Vector3(90, 90, 1)
				body_mat = sm
			m = sm
		mi.set_surface_override_material(s, m)

# ---------- the join between two clips ----------
# The animation player fades from one clip to the next at an even rate, so every bone sets off at full speed on the
# frame the fade begins and stops dead on the frame it ends. For a moment after a change of clip the pose is
# therefore followed softly (each bone a twelfth of a second behind), which rounds both corners.
const SOFT_TAU := 0.085
var _soft_t := 0.0             # seconds of softness still owed
var _soft_tau := 0.0
var _soft_bones := PackedInt32Array()
var _soft_q: Array = []        # the pose as last shown, bone by bone (before the legs, the posture and the arms)
var _soft_p := Vector3.ZERO

func _soft_begin(fade: float) -> void:
	if fade < 0.02 or skel == null: return
	_soft_t = fade + 0.3
	if not _soft_q.is_empty(): return
	if _soft_bones.is_empty():
		for i in skel.get_bone_count():
			var bn := skel.get_bone_name(i)
			if bn.begins_with("Bip01") and not bn.contains("Finger") and not bn.contains("Footsteps"): _soft_bones.append(i)
	# (outside the pose modifier the skeleton holds the pose as the old clip left it a frame ago: where to follow from)
	for i in _soft_bones: _soft_q.append(skel.get_bone_pose_rotation(i))
	if bones.has("Bip01"): _soft_p = skel.get_bone_pose_position(bones["Bip01"])

func _soften(dt: float) -> void:
	if _soft_q.is_empty(): return
	_soft_t -= dt
	if _soft_t > 0.0: _soft_tau = SOFT_TAU
	else:
		_soft_tau *= exp(-dt * 7.0)        # (let go gradually: dropped at once, whatever was still behind would jump)
		if _soft_tau < 0.004:
			_soft_q.clear(); _soft_tau = 0.0; return
	var k := 1.0 - exp(-dt / _soft_tau)
	for j in _soft_bones.size():
		var i := _soft_bones[j]
		var q: Quaternion = (_soft_q[j] as Quaternion).slerp(skel.get_bone_pose_rotation(i), k)
		_soft_q[j] = q; skel.set_bone_pose_rotation(i, q)
	if bones.has("Bip01"):
		var ri: int = bones["Bip01"]
		_soft_p = _soft_p.lerp(skel.get_bone_pose_position(ri), k); skel.set_bone_pose_position(ri, _soft_p)

func play(n: String, fade := 0.45) -> void:
	if cur == n: return
	if not anim.has_animation(n): return
	_soft_begin(fade)
	# from one travelling clip to another: start the new one where its feet are doing what the old one's are
	var at := -1.0
	if cur == "walk_start" and LEFT_STRIKE.has(n):
		# setting off ends about a third of a second after the right foot has come down
		at = fposmod(float(LEFT_STRIKE[n]) + 0.5 + 0.37 / anim.get_animation(n).length, 1.0) * anim.get_animation(n).length
	elif LEFT_STRIKE.has(n) and LEFT_STRIKE.has(cur) and anim.current_animation == cur and anim.current_animation_length > 0.0:
		var ph: float = anim.current_animation_position / anim.current_animation_length - float(LEFT_STRIKE[cur]) + float(LEFT_STRIKE[n])
		at = fposmod(ph, 1.0) * anim.get_animation(n).length
	anim.play(n, fade)
	if at >= 0.0: anim.seek(at, false)
	cur = n

## moving along under one of the travelling clips (or setting off, or coming to a stop)
func is_walking() -> bool: return cur in LOCO or cur == "walk_start" or cur == "walk_stop"

func set_speed(v: float) -> void:
	anim.speed_scale = v

func bone_world(n: String) -> Vector3:
	var i: int = bones.get(n, -1)
	if i < 0: return global_position
	return skel.global_transform * skel.get_bone_global_pose(i).origin

func head_pos() -> Vector3:
	return bone_world("Bip01 Head")

# ---------- face ----------

func set_face(n: String, w: float) -> void:
	if not face_mesh: return
	for i in blend.get(n, []): face_mesh.set_blend_shape_value(i, w)

static var debug_noface := OS.get_cmdline_user_args().has("--noface")
static var debug_noeyes := OS.get_cmdline_user_args().has("--noeyes")
static var debug_nolook := OS.get_cmdline_user_args().has("--nolook")

func update_face(dt: float, extra = null) -> void:
	if not visual_active: return
	if debug_noface: return
	var target := mood.duplicate()
	if extra: target.merge(extra, true)
	if mh: _realistic(target)
	if mh and key == "officer": _friendly(target)
	for k in FACE:
		var want: float = target.get(k, 0.0)
		var c: float = face.get(k, 0.0)
		face[k] = lerpf(c, want, 1.0 - exp(-dt * (18.0 if k in ["jaw", "aa", "oh"] else 4.0)))
	blink_t -= dt
	if blink_t <= 0.0:
		blink_phase = 0.16; blink_t = 2.5 + randf() * 4.0
	var bl: float = face.get("blink", 0.0)
	if blink_phase > 0.0:
		blink_phase = maxf(0.0, blink_phase - dt)
		bl = maxf(bl, sin((1.0 - blink_phase / 0.16) * PI))
	# stacked expressions can push the blendshapes into a grimace: keep every shape short of its extreme
	# (the MetaHuman's smile is subtler than the Rocketbox one, so it may go to full strength)
	for k in FACE:
		var full: bool = k in ["jaw", "aa", "oh"]
		set_face(k, bl if k == "blink" else minf(face[k] * (1.0 if full else 0.8), 1.0 if full else 0.8))

# ---------- looking ----------

## Preserve the authored 60 Hz response at any rendering frame rate.
static func gaze_response(k: float, delta: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), maxf(delta, 0.0) * 60.0)

func look_at_point(p: Vector3, max_yaw: float, k: float, delta := 1.0 / 60.0) -> void:
	k = gaze_response(k, delta)
	var hp := head_pos()
	var yaw := U.wrapa(atan2(p.x - hp.x, p.z - hp.z) - rotation.y)
	if absf(yaw) > max_yaw + 0.7: yaw = 0.0
	var pitch := atan2(p.y - hp.y, maxf(0.3, Vector2(p.x - hp.x, p.z - hp.z).length()))
	look_yaw += (clampf(yaw, -max_yaw, max_yaw) - look_yaw) * k
	# the head tips ~20 degrees at most; the eyes look further up or down (0.45 rad threw the head right back)
	look_pitch += (clampf(pitch, -0.35, 0.3) - look_pitch) * k

func look_rest(pitch: float, k: float, delta := 1.0 / 60.0) -> void:
	k = gaze_response(k, delta)
	look_yaw += (0.0 - look_yaw) * k
	look_pitch += (pitch - look_pitch) * k

## rotate a bone by a world-space rotation, keeping its children attached
func rot_bone_world(i: int, dq: Quaternion) -> void:
	var sb := skel.global_basis.orthonormalized()
	var dq_s := Basis(sb.inverse() * Basis(dq) * sb)
	var gp := skel.get_bone_global_pose(i)
	gp.basis = dq_s * gp.basis
	skel.set_bone_global_pose(i, gp)

func _apply_look() -> void:
	if debug_nolook: return
	if lying: return
	var gy := rotation.y
	var right := Vector3(-cos(gy), 0, sin(gy))
	for bf in [["Bip01 Neck", 0.4], ["Bip01 Head", 0.6]]:
		var i: int = bones.get(bf[0], -1)
		if i < 0: continue
		var q := Quaternion(Vector3.UP, look_yaw * bf[1]) * Quaternion(right, look_pitch * bf[1])
		rot_bone_world(i, q)

func _eye_aim() -> void:
	if debug_noeyes: return
	if mh: _mh_eyes(); return
	if lying or eye_target == null or not bones.has("Bip01 LEye"): return
	var gy := rotation.y
	var right := Vector3(-cos(gy), 0, sin(gy))
	var q := Quaternion(Vector3.UP, look_yaw) * Quaternion(right, look_pitch)
	var hf: Vector3 = (q * Vector3(sin(gy), 0, cos(gy))).normalized()
	for n in ["Bip01 LEye", "Bip01 REye"]:
		var i: int = bones[n]
		var want: Vector3 = (eye_target - bone_world(n)).normalized()
		var ang := hf.angle_to(want)
		if ang < 1e-4: continue
		var dq := Quaternion(hf, want)
		rot_bone_world(i, Quaternion.IDENTITY.slerp(dq, minf(1.0, 0.38 / ang)))

## The expression table was tuned for the stylised Rocketbox heads. On a realistic face the same weights bare the teeth
## and stare: a raised upper lip with a dropped lower lip and wide eyes reads as a snarl, not delight. Scale those down.
const MH_SCALE := {"aa": 0.45, "jaw": 0.7, "oh": 0.8, "upperUpL": 0.1, "upperUpR": 0.1, "lowerDown": 0.2, "stretch": 0.2, "wide": 0.35, "sneerL": 0.4,
	"dimpleL": 0.6, "dimpleR": 0.6, "squint": 0.7, "eyeSquint": 0.6, "browOuter": 0.6, "smile": 0.45}
func _realistic(t: Dictionary) -> void:
	for k in MH_SCALE:
		if t.has(k): t[k] = t[k] * MH_SCALE[k]

## The MetaHuman's sculpted neutral is stern (heavy brows, mouth turned down), so the Officer gets a warmer resting
## face: a faint smile, crinkled eyes, lifted brows. Authored distress overrides this resting warmth.
func _friendly(t: Dictionary) -> void:
	# Warmth belongs to the resting face; authored sorrow and anger must still read.
	var tension := maxf(t.get("frown", 0.0), maxf(t.get("browDown", 0.0), t.get("press", 0.0)))
	var warmth := 1.0 - clampf(tension * 1.5, 0.0, 1.0)
	t["smile"] = minf(t.get("smile", 0.0) + 0.1 * warmth, 1.0)
	t["squint"] = minf(t.get("squint", 0.0) + 0.04 * warmth, 1.0)
	t["browUp"] = minf(t.get("browUp", 0.0) + 0.06 * warmth, 1.0)

## a real wrist bends ~70 degrees at most and is rarely seen past ~40: clamp each hand's rotation away from its rest
## (straight-wristed) orientation relative to the forearm. The gesture clips plus the arm IK otherwise fold hands back.
const WRIST_LIMIT := deg_to_rad(28.0)
func _limit_wrists() -> void:
	for side in ["L", "R"]:
		var c: int = bones.get("Bip01 %s Hand" % side, -1)
		if c < 0: continue
		var rest := skel.get_bone_rest(c).basis.get_rotation_quaternion()
		var cur := skel.get_bone_pose_rotation(c)
		var dev := rest.inverse() * cur
		var ang := dev.get_angle()
		if ang > PI: ang = TAU - ang
		if ang <= WRIST_LIMIT: continue
		skel.set_bone_pose_rotation(c, rest * Quaternion.IDENTITY.slerp(dev, WRIST_LIMIT / ang))

## the MetaHuman's eyes turn by blendshape: the gaze direction relative to the head becomes in/out/up/down weights
func _mh_eyes() -> void:
	var yaw := 0.0; var pitch := 0.0
	if not lying and eye_target != null:
		var gy := rotation.y
		var right := Vector3(-cos(gy), 0, sin(gy))
		var q := Quaternion(Vector3.UP, look_yaw) * Quaternion(right, look_pitch)
		var hf: Vector3 = (q * Vector3(sin(gy), 0, cos(gy))).normalized()
		var hr: Vector3 = q * right
		var want: Vector3 = (eye_target - bone_world("Bip01 Head") - Vector3(0, 0.09, 0)).normalized()
		yaw = clampf(atan2(-want.dot(hr), want.dot(hf)), -0.6, 0.6)
		pitch = clampf(asin(clampf(want.y, -1, 1)) - asin(clampf(hf.y, -1, 1)), -0.5, 0.4)
	_eye_yaw = lerpf(_eye_yaw, yaw, 1.0 - exp(-_dt * 22.0))
	_eye_pitch = lerpf(_eye_pitch, pitch, 1.0 - exp(-_dt * 22.0))
	yaw = _eye_yaw; pitch = _eye_pitch
	var lk := yaw / 0.6          # + : to his left
	var down := maxf(-pitch / 0.5, face.get("lookDown", 0.0) * 0.8)
	var w := {"EyeLookOutLeft": maxf(lk, 0), "EyeLookInRight": maxf(lk, 0), "EyeLookInLeft": maxf(-lk, 0), "EyeLookOutRight": maxf(-lk, 0),
		"EyeLookUpLeft": maxf(pitch / 0.4, 0), "EyeLookUpRight": maxf(pitch / 0.4, 0), "EyeLookDownLeft": down, "EyeLookDownRight": down}
	for n in w: if mh_eyes.has(n): mh.set_blend_shape_value(mh_eyes[n], minf(w[n], 1.0))

## things that ride on a bone: epaulettes and handkerchiefs on the Officer, the iron collar on the condemned man
func attach(bone_name: String, node: Node3D, off: Array, bone2 := "", f := 0.0) -> Node3D:
	get_parent().add_child(node)
	if key != "condemned":
		for n in [node] + node.find_children("*", "VisualInstance3D", true, false):
			if n is VisualInstance3D: n.layers = 1 << 5
	attachments.append({"node": node, "bone": bone_name, "off": off, "bone2": bone2, "f": f})
	return node

func _update_attachments() -> void:
	if attachments.is_empty(): return
	var gy := rotation.y
	var heading := Basis(Vector3.UP, gy)
	# They sit on the chest and shoulders, so they lean, bend and twist with the chest: its turn away from standing
	# upright and square to the way he faces. (They used to keep level and square whatever his body did.)
	var lean := Basis()
	var ci: int = bones.get("Bip01 Spine2", -1)
	if ci >= 0 and not lying:
		var now := (skel.global_basis * skel.get_bone_global_pose(ci).basis).orthonormalized()
		# (upright: the bone as it rests, in the world. This used to leave out how the model itself is turned inside the
		# character, and so found him leaning by that much always: his epaulettes swung round behind his neck.)
		var upright := (skel.global_basis * skel.get_bone_global_rest(ci).basis).orthonormalized()
		var q := (now * upright.inverse()).get_rotation_quaternion()
		# (no further than a deep bow: a pose that folds him double should not swing them through his coat)
		var ang := q.get_angle()
		if ang > 0.9: q = Quaternion(q.get_axis(), 0.9)
		if ang > 0.001: lean = Basis(q)
	for a in attachments:
		var p := bone_world(a.bone)
		if a.bone2 != "": p = p.lerp(bone_world(a.bone2), a.f)
		var o: Array = a.off
		a.node.position = p + lean * (heading * Vector3(o[0], o[1], o[2]))
		a.node.basis = lean * heading * Basis.from_euler(Vector3(o[3] if o.size() > 3 else 0.0, 0.0, o[4] if o.size() > 4 else 0.0), EULER_ORDER_XYZ)
		a.node.visible = visible and not lying and not stripped

## called by the skeleton modifier once the animation has posed the body
var _breath_t := randf() * 10.0
var _breath_rate := 0.23 + randf() * 0.05      # breaths per second, a little different for everyone

## life between the clips: a slow breath in the chest and shoulders, and a faint sway of weight
func _breathe(dt: float) -> void:
	if lying or debug_nolook: return
	_breath_t += dt
	var ph := _breath_t * TAU * _breath_rate
	var b := sin(ph) * 0.5 + 0.5
	b = b * b * (3.0 - 2.0 * b)                  # inhale eases in and out
	var gy := rotation.y
	var right := Vector3(-cos(gy), 0, sin(gy))
	var fwd := Vector3(sin(gy), 0, cos(gy))
	for e in [["Bip01 Spine1", -0.012], ["Bip01 Spine2", -0.018]]:
		var i: int = bones.get(e[0], -1)
		if i >= 0: rot_bone_world(i, Quaternion(right, e[1] * b))
	for side in ["L", "R"]:
		var i: int = bones.get("Bip01 %s Clavicle" % side, -1)
		if i >= 0: rot_bone_world(i, Quaternion(fwd, (0.02 if side == "L" else -0.02) * b))
	# weight drifting from foot to foot, very slowly
	var sway := sin(_breath_t * 0.21 + rotation.y * 3.0) * 0.008
	var p: int = bones.get("Bip01 Spine", -1)
	if p >= 0: rot_bone_world(p, Quaternion(fwd, sway))

func _modify(dt: float) -> void:
	_dt = dt
	# a turn that nobody is steering any more (he has arrived, the clip is over) runs out; it does not stop dead
	if absf(yaw_v) > 0.002 and Engine.get_process_frames() - _yaw_frame >= 1:
		rotation.y += yaw_v * dt; yaw_v *= exp(-dt * 9.0)
	_soften(dt)
	_legs(dt)
	_posture()
	_breathe(dt)
	_apply_look()
	# the shoulders hang from the neck in this skeleton, so arms are posed after the head has turned
	# wrists first: the limit only changes the hand's angle to the forearm, which the arm IK keeps, and props held in
	# the hand (the drawing, the rag) are placed from the final finger positions inside modify_cb
	_limit_wrists()
	if modify_cb.is_valid(): modify_cb.call(self, dt)
	_hang(dt)
	_eye_aim()
	_update_attachments()
	# (outside this step the engine gives back the pose as the clip left it, so the gait test is handed the feet as shown)
	for bn in track_bones:
		if bones.has(bn): shown_bones[bn] = bone_world(bn)
	if track_feet:
		# (the ankle, the toe joint, and the whole foot bone as shown)
		for sd in ["L", "R"]:
			var fx := skel.global_transform * skel.get_bone_global_pose(bones["Bip01 %s Foot" % sd])
			shown_feet[sd] = fx.origin; shown_feet[sd + "t"] = bone_world("Bip01 %s Toe0" % sd); shown_feet[sd + "x"] = fx

static var track_feet := false
var shown_feet := {}
static var track_bones: Array = []      # (for motion_trace.gd: bone names to note the shown place of, every frame)
var shown_bones := {}

# ---------- legs: feet that stay where they are planted, on the ground that is really under them ----------
#
# The walk clip plays on the spot while the game moves the character, so on its own a foot on the ground drifts along
# the sand (the body turns, clips blend, his pace is not quite the clip's) and floats or sinks on a slope.
# Here a foot is held by the part of it that is on the ground. The heel is caught where it comes down; once the foot
# has rolled flat it is the ball of the foot that is held, and it stays held while the heel rises over it, until the
# toe leaves the ground. The held point does not move. The foot rolls over it as the clip rolls it (only its heading
# is kept, so a body turning above it does not turn it), the leg is solved to reach it over the real ground, and the
# hips drop a little when the legs would otherwise be too short. By the time a foot is let go it is a little way
# from where the clip has it; that is given back while the foot is in the air.
# (It used to be the ankle that was held, stiff, from the moment it came within 2 cm of its resting height until it
# rose 2 cm again. In the brisk walk that caught the left foot a tenth of a second before it landed, 10 cm short and
# toes up, kept it toes up through the whole step, and let it go while the toe was still down: the foot then slid
# forward along the ground to catch the clip up. tools: --gaittest measures all three.)
# Pace comes from the length of the stride first and its quickness second (set_pace), and each character carries
# himself in his own way (GAITS).

const GAITS := {
	# "bias" leans his choice of clip: over 1 he takes the brisk walk sooner, under 1 he keeps to the slow one longer
	"officer": {"stride": 1.04, "slouch": -0.035, "head": 0.0, "swing": 1.7, "lean": 0.03, "bias": 1.2},      # upright, brisk, arms swinging
	"soldier": {"stride": 0.97, "slouch": 0.1, "head": 0.05, "swing": 1.4, "lean": 0.02, "bias": 1.0},        # slack and heavy
	"condemned": {"stride": 0.93, "slouch": 0.12, "head": 0.08, "swing": 1.3, "lean": 0.02, "bias": 0.92},    # hunched, careful steps
}
const HIPS_MAX := 0.07         # more than this and he walks in a crouch
const STRIDE_MAX := 1.2        # these legs cannot step much longer than the clip's own stride without squatting
static var debug_nolegs := OS.get_cmdline_user_args().has("--nolegs")
var legs_on := false
var gait := {"stride": 1.0, "slouch": 0.0, "head": 0.0, "swing": 1.0, "lean": 0.0, "bias": 1.0}
var loco := "walk"            # the travelling clip that suits the pace he was last set
var stride := 1.0             # how far the clip's steps are stretched (or, turning on the spot, shrunk)
var pace := 0.0               # metres a second, as last set
var vel := 0.0                # for whoever is steering this character: its eased speed
var stepping := false         # turning on the spot with small steps
var _ankle_h := 0.09
var _leg_len := 0.8
var _feet := {"L": _free_foot(), "R": _free_foot()}
# in each foot bone's own frame: the ball of the foot (the toe joint) and the point of the heel that meets the ground
var _ball_loc := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _heel_loc := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _side_loc := {"L": Vector3.RIGHT, "R": Vector3.RIGHT}      # and the axis across the foot, which stays level as it rolls
var _ball_h := 0.01
var _hips_drop := 0.0
var _stretch_v := 0.0
var _stretch := 1.0            # the stride as the feet are stretched to it now (eased: a clip fades into the next, and its stride with it)
var _last_root := Vector3(1e9, 0, 0)
var dbg_locks := 0            # for the gait test: feet caught, and feet let go before the clip lifted them
var dbg_breaks := 0
var dbg_why := [0, 0, 0]

## a foot nothing has hold of.  on: "" (free), "heel" or "ball" (the part of it that is held);  at: where that part
## is held, in the world;  yaw: the foot's heading when it was caught;  off, turn: how far the foot as shown is from
## the foot as the clip has it, along the ground and in heading;  wait: let go because it could not stay, and not to
## be caught again until it has stepped back to the clip;  low: seconds it has been near the ground uncaught;
## heel, ball: where the clip had those two points a frame ago, in his own frame (seen: if it did)
static func _free_foot() -> Dictionary:
	return {"on": "", "at": Vector3.ZERO, "yaw": 0.0, "off": Vector3.ZERO, "offv": Vector3.ZERO, "turn": 0.0, "wait": false, "step": 0.0, "low": 0.0, "seen": false, "heel": Vector3.ZERO, "ball": Vector3.ZERO}

func _legs_setup() -> void:
	legs_on = GAITS.has(key) and not debug_nolegs and bones.has("Bip01 L Thigh") and bones.has("Bip01 L Foot") and bones.has("Bip01 L Toe0") and bones.has("Bip01 R Toe0")
	if GAITS.has(key): gait = GAITS[key]
	if not legs_on: return
	var th := skel.get_bone_global_rest(bones["Bip01 L Thigh"]).origin
	var ca := skel.get_bone_global_rest(bones["Bip01 L Calf"]).origin
	var ft := skel.get_bone_global_rest(bones["Bip01 L Foot"]).origin
	_leg_len = (th.distance_to(ca) + ca.distance_to(ft)) * SCALE
	_ankle_h = ft.y * SCALE
	for sd in ["L", "R"]:
		var fr := skel.get_bone_global_rest(bones["Bip01 %s Foot" % sd])
		var toe := skel.get_bone_global_rest(bones["Bip01 %s Toe0" % sd]).origin
		var ahead := Vector3(toe.x - fr.origin.x, 0, toe.z - fr.origin.z).normalized()
		_ball_loc[sd] = fr.basis.inverse() * (toe - fr.origin)
		_side_loc[sd] = fr.basis.inverse() * Vector3.UP.cross(ahead)
		# (the heel meets the ground a little behind the ankle)
		_heel_loc[sd] = fr.basis.inverse() * (Vector3(fr.origin.x, 0.0, fr.origin.z) - ahead * 0.035 / SCALE - fr.origin)
		_ball_h = toe.y * SCALE

## move at v metres a second: the clip whose own speed is nearest (slow walk, brisk walk, run), then half of what is
## left made up by the length of the stride and half by its quickness
func set_pace(v: float) -> void:
	pace = v; stepping = false
	var best := loco; var best_cost := INF
	for n in LOCO:
		if not CLIP_MPS.has(n) or (n == "run" and v < 1.9): continue
		# (a clip already in use is kept a little longer, so he does not flicker between two at their boundary)
		var cost := absf(log(maxf(v, 0.05) * float(gait.get("bias", 1.0)) / float(CLIP_MPS[n]))) - (0.12 if n == loco else 0.0)
		if cost < best_cost: best_cost = cost; best = n
	loco = best
	var own: float = CLIP_MPS.get(loco, WALK_MPS)
	stride = minf(clampf(sqrt(maxf(v, 0.01) / own), 0.8, 1.18) * gait.stride, STRIDE_MAX)
	set_speed(clampf(v / (own * stride), 0.0, 2.3))

## turning on the spot: the walk, with steps too small to go anywhere
func set_stepping() -> void:
	pace = 0.0; stepping = true; stride = 0.12
	set_speed(1.0)

func set_standing() -> void:
	pace = 0.0; stepping = false; stride = 1.0
	set_speed(1.0)

# ---------- setting off and coming to a stop, with their own clips ----------
#
# While one of these plays, his speed over the ground is the clip's own speed at that moment (times the stride it is
# stretched to), so whoever steers him asks start_speed() or stop_speed() instead of easing a speed of their own.
# The stop is steered as it goes: its stride is whatever makes the clip's remaining travel equal the distance left,
# so its last step lands on the mark.

var gait_phase := ""          # "", "start" or "stop"

## the clip to play while he is moving
func walk_clip() -> String:
	return "walk_start" if gait_phase == "start" else ("walk_stop" if gait_phase == "stop" else loco)

func _clip_pos() -> float:
	return clampf(anim.current_animation_position / maxf(anim.current_animation_length, 0.001), 0.0, 1.0)

func _profile(n: String, pos: float) -> float:
	var pr: PackedFloat32Array = CLIP_PROFILE[n]
	var f := clampf(pos, 0.0, 1.0) * 16.0; var i := mini(int(f), 15)
	return lerpf(pr[i], pr[i + 1], f - i)

## metres the clip still covers from `pos` to its end, at its own stride
func _travel_left(n: String, pos: float) -> float:
	var total := 0.0; var span := (1.0 - pos) * anim.get_animation(n).length
	for i in 24: total += _profile(n, pos + (1.0 - pos) * (i + 0.5) / 24.0) * span / 24.0
	return total

## from standing: true if the setting-off clip has taken over (then ask start_speed() each frame)
func begin_start(want_v: float) -> bool:
	if anim == null or not legs_on or not CLIP_PROFILE.has("walk_start") or gait_phase != "": return false
	gait_phase = "start"; stepping = false; turning_clip = ""
	stride = clampf(want_v / maxf(_profile("walk_start", 1.0), 0.1), 0.75, 1.15)
	cur = ""; play("walk_start", 0.2); set_speed(1.0)
	return true

func start_speed() -> float:
	if gait_phase != "start": return pace
	if anim.current_animation != "walk_start":
		gait_phase = ""; return pace
	var pos := _clip_pos()
	pace = _profile("walk_start", pos) * stride
	if pos >= 0.94: gait_phase = ""
	return pace

## how much room a stop from v metres a second wants
func stop_need(v: float) -> float:
	if not CLIP_PROFILE.has("walk_stop"): return 0.0
	return float(CLIP_TRAVEL["walk_stop"]) * v / maxf(_profile("walk_stop", 0.0), 0.1)

## walking, with `dist` left to go: true if the stopping clip has taken over (then ask stop_speed(dist) each frame)
func begin_stop(dist: float) -> bool:
	if anim == null or not legs_on or not CLIP_PROFILE.has("walk_stop") or gait_phase != "": return false
	if not (cur in ["walk", "walk_fast"]) or anim.current_animation != cur: return false
	# come into the clip where its feet are doing what his are: it opens with the left foot about to come down, and
	# its right follows 0.46 s later
	var len_: float = anim.current_animation_length; var rate := maxf(anim.speed_scale, 0.2)
	var ph := anim.current_animation_position / len_
	var t_left := fposmod(float(LEFT_STRIKE[cur]) - ph, 1.0) * len_ / rate
	var t_right := fposmod(float(LEFT_STRIKE[cur]) + 0.5 - ph, 1.0) * len_ / rate
	var sl: float = anim.get_animation("walk_stop").length
	var at := clampf(0.34 - t_left, 0.0, 0.34) if t_left < t_right else clampf(0.8 - t_right, 0.34, 0.8)
	var left := _travel_left("walk_stop", at / sl)
	var k := dist / maxf(left, 0.05)
	if k < 0.45 or k > 1.35: return false          # too near or too far for this clip to land on the mark
	gait_phase = "stop"; stepping = false; stride = k
	cur = ""; play("walk_stop", 0.2); anim.seek(at, false); set_speed(1.0)
	return true

func stop_speed(dist: float) -> float:
	if gait_phase != "stop": return pace
	if anim.current_animation != "walk_stop":
		gait_phase = ""; return pace
	var pos := _clip_pos()
	var left := _travel_left("walk_stop", pos)
	# told to go on somewhere further: give the stop up
	if dist > left * 1.8 + 0.35:
		gait_phase = ""; return pace
	if pos >= 0.97 or left < 0.004:
		gait_phase = ""; pace = 0.0; return 0.0
	stride = clampf(dist / left, 0.35, 1.5)
	pace = _profile("walk_stop", pos) * stride
	return pace

## Turning on the spot with the quarter-turn clip: called once a frame while he should turn to face `to_yaw`; true
## while the turn is still going. The clip's feet step round; the body is turned here, by as much of the whole
## angle as the clip has got through its own turn, so the feet and the body agree (the legs' locks take up the rest
## when the angle is not a quarter turn).
const TURN_PLAYBACK := 1.55
var turning_clip := ""
var _turn_from := 0.0
var _turn_settle := false

## Turn the body toward `yaw` without a jolt: it gathers speed and loses it again (`smooth` is about half the time it
## takes). Whoever turns him calls this every frame; the speed he has is kept between calls, so one turn runs into
## the next (a turn on the spot into walking off) without a break.
var yaw_v := 0.0
var _yaw_frame := -10
func ease_yaw(yaw: float, smooth: float, dt: float) -> void:
	_yaw_frame = Engine.get_process_frames()
	var om := 2.0 / maxf(smooth, 0.01); var x := om * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := wrapf(rotation.y - yaw, -PI, PI)
	var temp := (yaw_v + om * change) * dt
	yaw_v = (yaw_v - om * temp) * e
	rotation.y = yaw + (change + temp) * e

func turn_toward(to_yaw: float, dt: float) -> bool:
	if anim == null or not CLIP_YAW.has("turn_l") or not legs_on:
		# (no clip to hand: ease round)
		ease_yaw(to_yaw, 0.5, dt)
		return absf(wrapf(to_yaw - rotation.y, -PI, PI)) > 0.17
	if turning_clip == "":
		turning_clip = "turn_l" if wrapf(to_yaw - rotation.y, -PI, PI) > 0.0 else "turn_r"
		_turn_from = rotation.y; _turn_settle = false
		cur = ""; play(turning_clip, 0.2)
		stepping = false; stride = 1.0; pace = 0.0
	set_speed(TURN_PLAYBACK)
	if _turn_settle:
		# the clip is over: the last of the turn is eased out (it used to be put there, and the turn stopped dead)
		ease_yaw(to_yaw, 0.1, dt)
		if absf(wrapf(to_yaw - rotation.y, -PI, PI)) < 0.012 and absf(yaw_v) < 0.08:
			turning_clip = ""; _turn_settle = false
			return false
		return true
	if anim.current_animation != turning_clip or anim.current_animation_length <= 0.0:
		cur = ""; play(turning_clip, 0.2)
		return true
	var pos := clampf(anim.current_animation_position / anim.current_animation_length, 0.0, 1.0)
	var curve: PackedFloat32Array = CLIP_YAW[turning_clip]
	var f := pos * 32.0; var i := mini(int(f), 31)
	var done := lerpf(curve[i], curve[i + 1], f - i)
	# (led there, not put there: played half as fast again, the clip's own turning sets off and ends with a jerk)
	ease_yaw(_turn_from + wrapf(to_yaw - _turn_from, -PI, PI) * done, 0.07, dt)
	if pos >= 0.96: _turn_settle = true
	return true

func _legs(dt: float) -> void:
	if not legs_on or lying or cur == "sit" or model.get_parent() != self: return
	var root := global_position
	# only for someone standing on the ground itself (not in the boat, on the ladder, or lifted for a scene)
	if absf(root.y - Terrain.ground_at(root.x, root.z)) > 0.06:
		_last_root = Vector3(1e9, 0, 0); return
	# set down somewhere new (a cut, a jump between scenes): let go of everything
	if root.distance_to(_last_root) > 0.6:
		for sd in _feet: _feet[sd] = _free_foot()
		_hips_drop = 0.0; _stretch = stride if is_walking() else 1.0; _stretch_v = 0.0
	_last_root = root
	var gy := rotation.y
	var fwd := Vector3(sin(gy), 0, cos(gy))
	var walking := is_walking()
	var sb := skel.global_basis
	# (turning on the spot his steps are an eighth of the clip's; when that ends, or begins, the feet must not jump)
	var s_om := 2.0 / 0.12; var s_x := s_om * dt
	var s_e := 1.0 / (1.0 + s_x + 0.48 * s_x * s_x + 0.235 * s_x * s_x * s_x)
	var s_ch := _stretch - (stride if walking else 1.0)
	var s_tmp := (_stretch_v + s_om * s_ch) * dt
	_stretch_v = (_stretch_v - s_om * s_tmp) * s_e
	_stretch = (stride if walking else 1.0) + (s_ch + s_tmp) * s_e
	# Walking, a part of the foot counts as landed once it is low and the clip has all but stopped moving it over the
	# ground: a foot swinging in comes within 2 cm of the ground well before it is down, and still travelling.
	var slow := maxf(0.25, pace * 0.4)
	var mine := Basis(Vector3.UP, -gy)
	var goals := {}
	for sd in ["L", "R"]:
		var st: Dictionary = _feet[sd]
		var fi: int = bones["Bip01 %s Foot" % sd]
		var ankle := bone_world("Bip01 %s Foot" % sd)
		var foot_basis := (sb * skel.get_bone_global_pose(fi).basis)
		# where the clip puts the foot: its step stretched to the stride
		var tgt := ankle
		tgt += fwd * (ankle - root).dot(fwd) * (_stretch - 1.0)
		var to_heel: Vector3 = foot_basis * _heel_loc[sd]; var to_ball: Vector3 = foot_basis * _ball_loc[sd]
		# (its heading is taken across the foot: the line from ankle to toe stands upright as the heel rises)
		var along: Vector3 = (foot_basis * _side_loc[sd]).cross(Vector3.UP)
		var head := atan2(along.x, along.z)
		# how high the clip has the ankle and the ball of the foot over where they rest, and how fast it is moving
		# the heel and the ball over the ground
		var lift := ankle.y - root.y - _ankle_h
		var ball_lift := ankle.y + to_ball.y - root.y - _ball_h
		var held: bool = st.on != ""
		var heel_down := lift < (0.028 if held else 0.02)
		var ball_down := ball_lift < (0.028 if held else 0.02)
		# (taken in his own frame, as if he were going straight ahead at his pace: a point still on the ground then
		# moves back in that frame at his pace. So his turning does not count: he may turn over a foot that is down)
		var heel_c: Vector3 = mine * (tgt + to_heel - root); var ball_c: Vector3 = mine * (tgt + to_ball - root)
		var heel_v := 1e9; var ball_v := 1e9
		if st.seen and dt > 1e-5:
			heel_v = Vector2(heel_c.x - st.heel.x, heel_c.z - st.heel.z + pace * dt).length() / dt
			ball_v = Vector2(ball_c.x - st.ball.x, ball_c.z - st.ball.z + pace * dt).length() / dt
		st.seen = true; st.heel = heel_c; st.ball = ball_c
		if held:
			st.turn = wrapf(st.yaw - head, -PI, PI)
			# up on the ball of the foot it can pivot: it comes round to the heading the clip has for it
			if st.on == "ball" and not heel_down:
				st.turn *= exp(-dt * 8.0); st.yaw = head + st.turn
			var w := Basis(Vector3.UP, st.turn)
			if st.on == "heel" and ball_down:
				# rolled flat: from here it is the ball of the foot that is held, where the roll has put it
				st.at = st.at - w * to_heel + w * to_ball; st.on = "ball"
			var from: Vector3 = st.at - w * (to_ball if st.on == "ball" else to_heel)
			var off_now := Vector3(from.x - tgt.x, 0, from.z - tgt.z)
			# (how fast the clip is leaving it behind: let go, it sets off from rest and gathers that speed, not at it)
			st.offv = ((off_now - st.off) / maxf(dt, 1e-4)).limit_length(3.0)
			st.off = off_now
			if not (ball_down or (st.on == "heel" and heel_down)):
				st.on = ""                                    # the clip has lifted it
			elif st.off.length() > 0.2 or absf(st.turn) > 0.6:
				# the body has left it behind, or turned too far over it (out of reach is judged below, hips and all)
				st.on = ""; st.wait = true; dbg_breaks += 1
				dbg_why[0] += int(st.off.length() > 0.2); dbg_why[1] += int(absf(st.turn) > 0.6)
		else:
			# what the hold has cost is given back: gathering speed and losing it again, not in a rush from the first frame
			var om := 2.0 / (0.17 if st.wait else 0.1); var x := om * dt        # (a step takes longer than a foot already in the air)
			var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
			var temp: Vector3 = (st.offv + st.off * om) * dt
			st.offv = (st.offv - temp * om) * e; st.off = (st.off + temp) * e
			st.turn *= exp(-dt * 13.0)
			var low: bool = heel_down or ball_down
			st.low = st.low + dt if low else 0.0
			if st.wait and (not low or (st.off.length() < 0.015 and absf(st.turn) < 0.05)): st.wait = false
			if low and not st.wait and heel_v < 1e8:
				# (a foot that has been low for a third of a second is held whatever the clip is doing with it)
				var sure: bool = not walking or st.low > 0.3
				# (nor does anything within a few millimetres of the ground wait for the clip to stop it)
				var what := ""
				if ball_down and (sure or ball_v < slow or ball_lift < 0.006): what = "ball"
				elif heel_down and (sure or heel_v < slow or ankle.y + to_heel.y - root.y < 0.008): what = "heel"
				if what != "":
					st.on = what; st.yaw = head + st.turn; st.low = 0.0; st.offv = Vector3.ZERO; dbg_locks += 1
					st.at = tgt + st.off + Basis(Vector3.UP, st.turn) * (to_ball if what == "ball" else to_heel)
		# the ankle: over the held point, or where the clip has it and what is left of the last hold
		var goal: Vector3 = tgt + st.off
		var up: float = maxf(lift, 0.0 if st.on != "" else -0.01)
		# a foot that has to move while the clip has it down is picked up a little, as a step, not dragged
		# (in an arc over the way it has to go: lifted in one frame, as it used to be, the knee jumped 9 cm with it)
		if st.wait:
			var left: float = st.off.length() + absf(st.turn) * 0.08
			st.step = maxf(st.step, left)
			up += minf(0.05, st.step * 0.6) * sin(PI * clampf(1.0 - left / maxf(st.step, 0.001), 0.0, 1.0))
		else: st.step = 0.0
		goal.y = Terrain.ground_at(goal.x, goal.z) + _ankle_h + up
		goals[sd] = [goal, Basis(Vector3.UP, st.turn) * foot_basis, lift]
	# the hips come down when a leg would be too short to reach its foot (a long stride, a slope)
	var need := 0.0
	var reach := _leg_len * 0.985
	for sd in ["L", "R"]:
		var hip := bone_world("Bip01 %s Thigh" % sd)
		var g: Vector3 = goals[sd][0]
		var flat := Vector2(g.x - hip.x, g.z - hip.z).length()
		var d_need := 0.0
		if hip.distance_to(g) > reach: d_need = (hip.y - g.y) - sqrt(maxf(reach * reach - flat * flat, 0.0))
		# a held foot the leg cannot reach even with the hips down is let go
		if _feet[sd].on != "" and (flat > reach * 0.97 or d_need > HIPS_MAX + 0.05):
			_feet[sd].on = ""; _feet[sd].wait = true; dbg_breaks += 1; dbg_why[2] += 1
		need = maxf(need, minf(d_need, HIPS_MAX))
	# (the pose starts fresh from the clip every frame, so this is the whole drop wanted, not an addition to the last)
	_hips_drop = lerpf(_hips_drop, clampf(need, 0.0, HIPS_MAX), 1.0 - exp(-dt * 16.0))
	if _hips_drop > 0.0005:
		var ri: int = bones["Bip01"]
		var gp_ := skel.get_bone_global_pose(ri)
		gp_.origin += sb.inverse() * Vector3(0, -_hips_drop, 0)
		skel.set_bone_global_pose(ri, gp_)
	for sd in ["L", "R"]:
		var fi: int = bones["Bip01 %s Foot" % sd]
		_leg_ik(sd, goals[sd][0], fwd)
		# the foot keeps the clip's roll from heel to toe (and, while it is held, the heading it was caught at), tipped
		# to the slope while it is down
		var gpf := skel.get_bone_global_pose(fi)
		var want: Basis = goals[sd][1]
		var down := 1.0 - clampf(goals[sd][2] / 0.06, 0.0, 1.0)
		if down > 0.01:
			var g: Vector3 = goals[sd][0]
			var n := Vector3(Terrain.ground_at(g.x - 0.12, g.z) - Terrain.ground_at(g.x + 0.12, g.z), 0.24, Terrain.ground_at(g.x, g.z - 0.12) - Terrain.ground_at(g.x, g.z + 0.12)).normalized()
			if n.y < 0.999: want = Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(n, down).normalized())) * want
		gpf.basis = (sb.inverse() * want).orthonormalized()
		skel.set_bone_global_pose(fi, gpf)

## put the ankle of `side` at `target` (world), bending the knee in the plane it is already in
func _leg_ik(side: String, target: Vector3, fwd: Vector3) -> void:
	var A: int = bones["Bip01 %s Thigh" % side]
	var B: int = bones["Bip01 %s Calf" % side]
	var a := bone_world("Bip01 %s Thigh" % side)
	var b := bone_world("Bip01 %s Calf" % side)
	var c := bone_world("Bip01 %s Foot" % side)
	if c.distance_squared_to(target) < 1e-8: return
	var lab := b.distance_to(a); var lcb := c.distance_to(b)
	var lat := clampf(target.distance_to(a), 0.05, lab + lcb - 0.004)
	var ca := c - a; var ba := b - a; var ta := target - a
	var ac_ab_0 := _vangle(ca, ba); var ac_at_0 := _vangle(ca, ta)
	var ba_bc_0 := _vangle(a - b, c - b)
	var ac_ab_1 := acos(clampf((lcb * lcb - lab * lab - lat * lat) / (-2.0 * lab * lat), -1.0, 1.0))
	var ba_bc_1 := acos(clampf((lat * lat - lab * lab - lcb * lcb) / (-2.0 * lab * lcb), -1.0, 1.0))
	# The knee bends in the plane the clip has it in; a leg the clip holds straight has no such plane (what is left
	# of one points anywhere, and changed from frame to frame: the knee jumped 9 cm sideways), so the straighter the
	# leg, the more it is simply knee-forward, and never knee-backward.
	var ahead := ca.cross(fwd)
	if ahead.length_squared() < 1e-9: return
	ahead = ahead.normalized()
	var own := ca.cross(ba)
	var share := clampf(own.length() / maxf(ca.length() * ba.length() * 0.14, 1e-6), 0.0, 1.0)
	var axis0 := ahead
	if share > 0.0 and own.dot(ahead) > 0.0: axis0 = ahead.lerp(own.normalized(), share).normalized()
	var axis1 := ca.cross(ta)
	axis1 = axis1.normalized() if axis1.length_squared() > 1e-10 else axis0
	var GA := _gbasis(A); var GB := _gbasis(B)
	var qa0 := skel.get_bone_pose_rotation(A); var qb0 := skel.get_bone_pose_rotation(B)
	var q0 := Quaternion((GA.inverse() * axis0).normalized(), ac_ab_1 - ac_ab_0)
	var q1 := Quaternion((GB.inverse() * axis0).normalized(), ba_bc_1 - ba_bc_0)
	var q2 := Quaternion((GA.inverse() * axis1).normalized(), ac_at_0)
	skel.set_bone_pose_rotation(A, (qa0 * (q0 * q2)).normalized())
	skel.set_bone_pose_rotation(B, (qb0 * q1).normalized())

## how each man carries himself: the set of his back and head, a lean into his stride, and how freely his arms swing
var _lean := 0.0
var _swing := 1.0
func _posture() -> void:
	if lying or cur == "sit" or debug_nolegs or model.get_parent() != self: return
	var gy := rotation.y
	var right := Vector3(-cos(gy), 0, sin(gy))
	var walking := is_walking() and not stepping
	# (the lean into his stride and the help given to his arms come and go over half a second: switched on with the
	# walk clip, they threw his hands 18 cm in a frame)
	var ease := 1.0 - exp(-_dt * 5.0)
	_lean = lerpf(_lean, gait.lean * clampf(pace / 1.2, 0.0, 1.6) if walking else 0.0, ease)
	var bend: float = gait.slouch + _lean
	if absf(bend) > 0.001:
		for e in [["Bip01 Spine", 0.3], ["Bip01 Spine1", 0.35], ["Bip01 Spine2", 0.35]]:
			var i: int = bones.get(e[0], -1)
			if i >= 0: rot_bone_world(i, Quaternion(right, -bend * e[1]))
	if absf(gait.head) > 0.001:
		var ni: int = bones.get("Bip01 Neck", -1)
		if ni >= 0: rot_bone_world(ni, Quaternion(right, -float(gait.head)))
	# (the slow walk barely moves the arms and is helped along; the brisk walk and the run swing them enough already)
	_swing = lerpf(_swing, (1.0 + (float(gait.swing) - 1.0) * (1.0 if cur == "walk" else 0.15)) if walking else 1.0, ease)
	var swing := _swing
	if absf(swing - 1.0) > 0.01:
		var fwd := Vector3(sin(gy), 0, cos(gy))
		for sd in ["L", "R"]:
			var ui: int = bones.get("Bip01 %s UpperArm" % sd, -1)
			if ui < 0: continue
			var dir := (bone_world("Bip01 %s Forearm" % sd) - bone_world("Bip01 %s UpperArm" % sd)).normalized()
			var ang := atan2(dir.dot(fwd), -dir.y)                 # how far forward of straight down the arm hangs
			rot_bone_world(ui, Quaternion(right, clampf(ang * (swing - 1.0), -0.5, 0.5)))

# ---------- two-bone arm IK, ported from the browser build ----------

func gp(n: String) -> Vector3:
	return bone_world(n)

func _gbasis(i: int) -> Basis:
	return (skel.global_basis * skel.get_bone_global_pose(i).basis).orthonormalized()

static func _vangle(u: Vector3, v: Vector3) -> float:
	return acos(clampf(u.dot(v) / (u.length() * v.length() + 1e-9), -1.0, 1.0))

## put the hand of `side` at `target` (world), blended by w
func ik(side: String, target: Vector3, w: float, pole_out := 0.32) -> void:
	if w <= 0.001: return
	var A: int = bones["Bip01 %s UpperArm" % side]
	var B: int = bones["Bip01 %s Forearm" % side]
	var C: int = bones["Bip01 %s Hand" % side]
	var a := bone_world("Bip01 %s UpperArm" % side)
	var b := bone_world("Bip01 %s Forearm" % side)
	var c := bone_world("Bip01 %s Hand" % side)
	var lab := b.distance_to(a); var lcb := c.distance_to(b)
	var lat := clampf(target.distance_to(a), 0.02, lab + lcb - 0.01)
	var ca := c - a; var ba := b - a; var ta := target - a
	var ac_ab_0 := _vangle(ca, ba); var ac_at_0 := _vangle(ca, ta)
	var ba_bc_0 := _vangle(a - b, c - b)
	var ac_ab_1 := acos(clampf((lcb * lcb - lab * lab - lat * lat) / (-2.0 * lab * lat), -1.0, 1.0))
	var ba_bc_1 := acos(clampf((lat * lat - lab * lab - lcb * lcb) / (-2.0 * lab * lcb), -1.0, 1.0))
	var axis0 := ca.cross(ba)
	if axis0.length_squared() < 1e-8:
		var back := Vector3(-sin(rotation.y), -0.6, -cos(rotation.y))
		axis0 = ta.cross(back)
	axis0 = axis0.normalized()
	var axis1 := ca.cross(ta)
	if axis1.length_squared() < 1e-10: axis1 = axis0
	axis1 = axis1.normalized()
	var GA := _gbasis(A); var GB := _gbasis(B)
	var qa0 := skel.get_bone_pose_rotation(A); var qb0 := skel.get_bone_pose_rotation(B)
	var q0 := Quaternion((GA.inverse() * axis0).normalized(), ac_ab_1 - ac_ab_0)
	var q1 := Quaternion((GB.inverse() * axis0).normalized(), ba_bc_1 - ba_bc_0)
	var q2 := Quaternion((GA.inverse() * axis1).normalized(), ac_at_0)
	var qa := qa0 * (q0 * q2)
	var qb := qb0 * q1
	skel.set_bone_pose_rotation(A, qa0.slerp(qa.normalized(), w))
	skel.set_bone_pose_rotation(B, qb0.slerp(qb.normalized(), w))
	# swing the elbow out, down and a little back, away from the body (rotating about shoulder-to-hand keeps the hand in place)
	var gy := rotation.y
	var fw := Vector3(sin(gy), 0, cos(gy)); var lf := Vector3(cos(gy), 0, -sin(gy))
	var out := lf if side == "L" else -lf
	var a2 := bone_world("Bip01 %s UpperArm" % side)
	var b2 := bone_world("Bip01 %s Forearm" % side)
	var c2 := bone_world("Bip01 %s Hand" % side)
	var pole := a2 + out * pole_out - fw * 0.12; pole.y -= 0.45
	var ax := c2 - a2
	if ax.length_squared() < 1e-6: return
	ax = ax.normalized()
	var vb := b2 - a2; var vp := pole - a2
	vb -= ax * vb.dot(ax); vp -= ax * vp.dot(ax)
	if vb.length_squared() < 1e-8 or vp.length_squared() < 1e-8: return
	var ang := vb.angle_to(vp)
	if vb.cross(vp).dot(ax) < 0: ang = -ang
	rot_bone_world(A, Quaternion(ax, ang * w))

## keep every part of the arm out of the torso: how close it comes, and which way is out
func arm_clear(side: String) -> Dictionary:
	var pel := gp("Bip01 Pelvis") + Vector3(0, 0.06, 0)
	var neck := gp("Bip01 Neck") - Vector3(0, 0.04, 0)
	var a := gp("Bip01 %s UpperArm" % side); var b := gp("Bip01 %s Forearm" % side); var c := gp("Bip01 %s Hand" % side)
	var ax := neck - pel
	var best_d := 9.0
	var best_dir = null
	for seg in [[a, b, 0.4], [b, c, 0.0]]:
		for k in 6:
			var pt: Vector3 = seg[0].lerp(seg[1], seg[2] + (1.0 - seg[2]) * k / 5.0)
			var tt := clampf((pt - pel).dot(ax) / ax.length_squared(), 0.0, 1.0)
			var q := pel + ax * tt
			var d := pt.distance_to(q) - 0.17
			if d < best_d:
				best_d = d
				var dir := pt - q; dir.y = 0
				best_dir = dir
	if best_dir != null and best_dir.length_squared() > 1e-6: best_dir = best_dir.normalized()
	else: best_dir = null
	return {"d": best_d, "dir": best_dir}

var _ik_soft := {}       # side -> how much of the reach asked for the arm has now, and how far its mark has been moved off the body
func ik_safe(side: String, target: Vector3, w: float, pole_out := 0.32) -> void:
	var A: int = bones["Bip01 %s UpperArm" % side]
	var Bf: int = bones["Bip01 %s Forearm" % side]
	var qa := skel.get_bone_pose_rotation(A); var qb := skel.get_bone_pose_rotation(Bf)
	var tg := target
	for i in 4:
		if i > 0:
			skel.set_bone_pose_rotation(A, qa); skel.set_bone_pose_rotation(Bf, qb)
		ik(side, tg, w, pole_out)
		var r := arm_clear(side)
		if r.d >= 0.03 or r.dir == null: break
		tg += r.dir * (0.045 - r.d)
	# still touching the body? hold the arm partway between the gesture and its resting pose, where it is clear
	var ok := w
	if arm_clear(side).d < 0.01:
		var lo := 0.0; var hi := w
		for i in 5:
			var mid := (lo + hi) * 0.5
			skel.set_bone_pose_rotation(A, qa); skel.set_bone_pose_rotation(Bf, qb)
			ik(side, tg, mid, pole_out)
			if arm_clear(side).d >= 0.01: lo = mid
			else: hi = mid
		ok = lo
	# What was found is led to, not jumped to. The search starts afresh every frame, and the frame the arm first
	# touched the body it could hand back a third of the reach it gave the frame before: his hand jumped 40 cm.
	# (For a few frames the arm may brush the body it is being kept off: better than the jump.)
	var fr := Engine.get_process_frames()
	var st: Dictionary = _ik_soft.get(side, {})
	var share := clampf(ok / w, 0.0, 1.0) if w > 0.001 else 1.0
	if st.is_empty() or fr - int(st.f) > 2: st = {"f": fr, "w": share, "wv": 0.0, "off": tg - target}
	else:
		var d := U.damp(st.w, share, st.wv, 0.11, _dt)
		st.w = clampf(d[0], 0.0, 1.0); st.wv = d[1]; st.f = fr
		st.off = (st.off as Vector3).lerp(tg - target, 1.0 - exp(-_dt * 12.0))
	_ik_soft[side] = st
	skel.set_bone_pose_rotation(A, qa); skel.set_bone_pose_rotation(Bf, qb)
	if w * float(st.w) > 0.001: ik(side, target + (st.off as Vector3), w * float(st.w), pole_out)
